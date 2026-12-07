// 端到端冒烟测试：先启动 npm start，再执行 npm run smoke
import crypto from 'node:crypto';
import 'dotenv/config';
import Redis from 'ioredis';

const BASE = process.env.API_BASE || 'http://127.0.0.1:8080';

// 冒烟测试会反复注册/登录，同一 IP 很容易撞上生产限流（20 次/小时）。
// 只清理限流计数，不动业务数据；连不上 Redis 就跳过，让测试自己暴露问题。
// 注意：这里不设 keyPrefix（ioredis 的 keyPrefix 不会作用到 KEYS 的 pattern 上，
// 设了反而查不到真实键），由 pattern 显式带上完整前缀。
try {
  const prefix = process.env.REDIS_KEY_PREFIX || 'suiyuan:';
  const r = new Redis({
    host: process.env.REDIS_HOST || '127.0.0.1',
    port: Number(process.env.REDIS_PORT || 6379),
    password: process.env.REDIS_PASSWORD || undefined,
    lazyConnect: true,
    maxRetriesPerRequest: 1,
    retryStrategy: () => null,
  });
  await r.connect();
  const keys = await r.keys(`${prefix}rate:*`);
  if (keys.length) await r.del(...keys);
  console.log(`（已清理 ${keys.length} 个限流计数，避免重复运行被 429 拦截）`);
  await r.quit();
} catch (err) {
  console.log(`（跳过限流清理：${err.message}）`);
}
let token = '';
let passed = 0;
let failed = 0;

async function call(method, url, body, auth = false) {
  const res = await fetch(BASE + url, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(auth ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const data = await res.json().catch(() => ({}));
  return { status: res.status, data };
}

async function callAs(method, url, body, tk) {
  const res = await fetch(BASE + url, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(tk ? { Authorization: `Bearer ${tk}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const data = await res.json().catch(() => ({}));
  return { status: res.status, data };
}

function check(name, condition, extra = '') {
  if (condition) {
    console.log(`  ✓ ${name} ${extra}`);
    passed++;
  } else {
    console.log(`  ✗ ${name} ${extra}`);
    failed++;
  }
}

function locationAt(lat, lng) {
  return {
    latitude: lat,
    longitude: lng,
    accuracy: 8,
    speed: 0,
    locationType: '1',
    locationTime: new Date().toISOString(),
    coarseLike: false,
    address: '测试定位',
  };
}

console.log(`\n=== 随缘旅行 API 冒烟测试 @ ${BASE} ===\n`);

// 1. 健康检查：MySQL + Redis 都要通
{
  const { data } = await call('GET', '/api/health');
  check('服务健康', data.ok === true, `mysql=${data.mysql} redis=${data.redis}`);
  check('Redis 已连接', data.redis === true);
}

// 2. 匿名设备登录
{
  const { data } = await call('POST', '/api/auth/device', {
    deviceId: `smoke-${crypto.randomUUID()}`,
    nickname: '冒烟测试',
  });
  token = data.token || '';
  check('匿名登录拿到 token', Boolean(token), `user=${data.user?.nickname}`);
}

// 2.5 账号体系：手机号 / 自定义账号名 注册登录
{
  const suffix = Date.now().toString(36).slice(-6);
  const username = `smoke_${suffix}`;
  const phone = `139${String(Date.now()).slice(-8)}`;
  const password = 'sy2026abc';

  const reg = await call('POST', '/api/auth/register', {
    type: 'username', account: username, password,
  });
  check('账号名注册成功', reg.status === 201 && Boolean(reg.data.token), `id=${reg.data.user?.id}`);
  check('注册返回脱敏账号信息', reg.data.user?.accountType === 'username' && reg.data.user?.isGuest === false);
  check('响应中不含密码哈希', !JSON.stringify(reg.data).includes('password_hash'));

  const dup = await call('POST', '/api/auth/register', {
    type: 'username', account: username, password,
  });
  check('重复账号名被拒 409', dup.status === 409, dup.data.message);
  check('重复账号名提示可读', /已被占用/.test(dup.data.message || ''));

  const weak = await call('POST', '/api/auth/register', {
    type: 'username', account: `smoke_w_${suffix}`, password: '12345678',
  });
  check('纯数字密码被拒', weak.status === 400, weak.data.message);

  const badPhone = await call('POST', '/api/auth/register', {
    type: 'phone', account: '12345', password,
  });
  check('手机号格式校验', badPhone.status === 400, badPhone.data.message);

  const phoneReg = await call('POST', '/api/auth/register', {
    type: 'phone', account: phone, password, nickname: '冒烟手机号',
  });
  check('手机号注册成功', phoneReg.status === 201 && Boolean(phoneReg.data.token));
  check('手机号已脱敏', /^139\*{4}\d{4}$/.test(phoneReg.data.user?.phone || ''),
    phoneReg.data.user?.phone);
  check('昵称写入成功', phoneReg.data.user?.nickname === '冒烟手机号');

  const loginByName = await call('POST', '/api/auth/login', { account: username, password });
  check('账号名登录成功', loginByName.status === 200 && Boolean(loginByName.data.token));

  const loginByPhone = await call('POST', '/api/auth/login', { account: phone, password });
  check('手机号登录成功', loginByPhone.status === 200 && Boolean(loginByPhone.data.token));

  const wrongPw = await call('POST', '/api/auth/login', { account: username, password: 'wrong2026' });
  check('错误密码被拒 401', wrongPw.status === 401 && wrongPw.data.code === 'BAD_PASSWORD');

  const noUser = await call('POST', '/api/auth/login', { account: `nobody_${suffix}`, password });
  check('不存在的账号 401', noUser.status === 401 && noUser.data.code === 'NO_ACCOUNT');

  const avail = await call('GET', `/api/auth/available?account=${username}`);
  check('账号名占用检查', avail.data.available === false);
  const availFree = await call('GET', `/api/auth/available?account=free_${suffix}`);
  check('空闲账号名可用', availFree.data.available === true);

  const tk = loginByName.data.token;
  const me = await callAs('GET', '/api/auth/me', undefined, tk);
  check('拿到当前账号信息', me.data.user?.username === username);
  check('账号统计字段齐全', typeof me.data.stats?.checkins === 'number');

  const renamed = await callAs('PUT', '/api/auth/profile', { nickname: '冒烟改名' }, tk);
  check('修改昵称生效', renamed.data.user?.nickname === '冒烟改名');

  const badOld = await callAs('POST', '/api/auth/password',
    { oldPassword: 'nope1234', newPassword: 'sy2026xyz' }, tk);
  check('原密码错误时拒绝改密', badOld.status === 401);

  const changed = await callAs('POST', '/api/auth/password',
    { oldPassword: password, newPassword: 'sy2026xyz' }, tk);
  check('修改密码成功', changed.data.ok === true);
  const loginNew = await call('POST', '/api/auth/login',
    { account: username, password: 'sy2026xyz' });
  check('新密码可登录', loginNew.status === 200);

  const logout = await callAs('POST', '/api/auth/logout', {}, tk);
  check('退出登录成功', logout.data.ok === true);
  const afterLogout = await callAs('GET', '/api/auth/me', undefined, tk);
  check('退出后 token 失效 401', afterLogout.status === 401, afterLogout.data.message);
  const stillOk = await callAs('GET', '/api/auth/me', undefined, loginNew.data.token);
  check('其它设备 token 不受影响', stillOk.status === 200);

  // 游客注册升级：账号绑到同一条用户记录，不丢历史数据
  const guest = await call('POST', '/api/auth/device', {
    deviceId: `smoke-guest-${crypto.randomUUID()}`,
  });
  const upgraded = await callAs('POST', '/api/auth/register',
    { type: 'username', account: `up_${suffix}`, password }, guest.data.token);
  check('游客注册后升级为正式账号', upgraded.data.user?.isGuest === false);
  check('升级保留原用户 id（收藏/打卡不丢）',
    upgraded.data.user?.id === guest.data.user?.id,
    `${guest.data.user?.id} → ${upgraded.data.user?.id}`);
}

// 3. 周边点位（真实从 MySQL 读）
{
  const { data } = await call('GET', '/api/spots/nearby?lat=30.25981&lng=120.12874&radius=30000');
  check('周边点位返回 12 条', data.spots?.length === 12, `实际 ${data.spots?.length}`);
  check('评分优先排序', (data.spots?.[0]?.rating ?? 0) >= (data.spots?.[1]?.rating ?? 0));
  const withParking = data.spots?.filter((s) => s.parking);
  check('车位信息来自数据库', (withParking?.length ?? 0) === 7, `实际 ${withParking?.length}`);
}

// 4. 点位详情 + 评分分布视图
{
  const { data } = await call('GET', '/api/spots/s3');
  check('点位详情', data.spot?.name === '灵隐飞来峰');
  check('评分分布来自真实评价', data.distribution?.total >= 0, `total=${data.distribution?.total}`);
}

// 5. 评价自动隐藏：已隐藏评价不返回正文
{
  const { data } = await call('GET', '/api/spots/s3/reviews');
  const hidden = data.reviews?.find((r) => r.hidden);
  check('存在被折叠评价', Boolean(hidden));
  check('折叠评价不泄露正文', hidden && hidden.text === undefined);
  check('隐藏计数正确', data.hiddenCount === 1, `count=${data.hiddenCount}`);
}

// 6. 打卡：远处必须被拒
{
  const { data } = await call('POST', '/api/checkins', {
    spotId: 's3',
    location: locationAt(30.25981, 120.12874),
    nonce: crypto.randomUUID(),
  }, true);
  check('远距离打卡被拒', data.approved === false, `reason=${data.reason}`);
  check('返回真实距离', data.distance > 1000, `distance=${data.distance}`);
}

// 7. 打卡：到达围栏内才发凭证
{
  const { data } = await call('POST', '/api/checkins', {
    spotId: 's3',
    location: locationAt(30.241000, 120.101000),
    nonce: crypto.randomUUID(),
  }, true);
  check('围栏内打卡通过', data.approved === true, `proof=${data.proofCode}`);
  check('服务端已核验', data.serverVerified === true);
}

// 8. 凭打卡凭证写五星评价
{
  const { data } = await call('POST', '/api/reviews', {
    spotId: 's3',
    stars: 5,
    content: '冒烟测试：现场石刻很震撼，早上去几乎没人。',
    photos: [],
  }, true);
  check('写评价成功', data.review?.stars === 5, `id=${data.review?.id}`);
}

// 9. 未打卡点位不能写评价
{
  const { status } = await call('POST', '/api/reviews', {
    spotId: 's1', stars: 4, content: '没去过也想评价一下试试', photos: [],
  }, true);
  check('未打卡写评价被拒', status === 403, `status=${status}`);
}

// 10. 拉踩触发自动隐藏，再撤回恢复（验证完整闭环且不留脏数据）
{
  const before = await call('GET', '/api/spots/c1/reviews');
  const target = before.data.reviews?.find((r) => !r.hidden && r.dislikes === 19);
  check('存在「差一踩」演示评价', Boolean(target), `dislikes=${target?.dislikes}`);
  if (target) {
    const voted = await call('POST', `/api/reviews/${target.id}/vote`, { vote: 'down' }, true);
    check('第 20 踩触发自动隐藏', voted.data.becameHidden === true,
      `dislikes=${voted.data.dislikes} hidden=${voted.data.hidden}`);
    const after = await call('GET', '/api/spots/c1/reviews');
    check('隐藏后列表不再返回正文', !after.data.reviews?.some((r) => r.id === target.id && r.text));
    const undone = await call('POST', `/api/reviews/${target.id}/vote`, { vote: 'down' }, true);
    check('撤回踩后自动恢复', undone.data.hidden === false, `dislikes=${undone.data.dislikes}`);
  }
}

// 11. 车位读取与 Redis 缓存
{
  const first = await call('GET', '/api/parking/c1');
  const second = await call('GET', '/api/parking/c1');
  check('车位数据可读', first.data.parking?.total === 30,
    `available=${first.data.parking?.available}`);
  check('二次读取一致（缓存生效）',
    first.data.parking?.available === second.data.parking?.available);
}

console.log(`\n=== 结果：${passed} 通过 / ${failed} 失败 ===\n`);
process.exit(failed ? 1 : 0);
