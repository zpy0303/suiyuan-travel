import crypto from 'node:crypto';
import cors from 'cors';
import express from 'express';
import { cfg } from './config.js';
import { query, queryOne, transaction, parseJson, healthCheck } from './db.js';
import {
  cacheGet, cacheSet, cacheDel, consumeNonce, rateLimit, cacheHealth,
} from './cache.js';
import { haversineMeters, evaluateCheckin, shouldHideReview } from './geo.js';
import { signToken, ensureUser, authRequired, verifyToken, revokeToken } from './auth.js';
import {
  createAccount, loginWithPassword, publicUser, validateAccount,
  userExists, validatePassword,
} from './accounts.js';
import { hashPassword, verifyPassword } from './password.js';

const app = express();
app.use(cors());
app.use(express.json({ limit: '1mb' }));

const wrap = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);
const fail = (res, code, message) => res.status(code).json({ ok: false, message });

function mapSpot(row, distanceMeters = null) {
  const image = row.image_url || '';
  return {
    id: row.id,
    name: row.name,
    type: row.type,
    latitude: Number(row.latitude),
    longitude: Number(row.longitude),
    address: row.address,
    free: Number(row.is_free) === 1,
    priceLabel: row.price_label,
    openTime: row.open_time,
    description: row.description || '',
    tip: row.tip || '',
    image,
    imageIsAsset: !/^https?:\/\//.test(image),
    gallery: parseJson(row.gallery, []),
    tags: parseJson(row.tags, []),
    facilities: parseJson(row.facilities, []),
    overnight: row.is_overnight === null ? null : Number(row.is_overnight) === 1,
    rating: Number(row.rating),
    ratingCount: Number(row.rating_count),
    distanceMeters,
    parking: null,
  };
}

async function getParking(spotId) {
  const cached = await cacheGet(`parking:${spotId}`);
  if (cached) return cached;
  const row = await queryOne(
    'SELECT available, total, source, updated_at FROM parking_status WHERE spot_id = ?',
    [spotId],
  );
  if (!row) return null;
  const value = {
    available: Number(row.available),
    total: Number(row.total),
    source: row.source,
    updatedAt: row.updated_at,
  };
  await cacheSet(`parking:${spotId}`, value, 60);
  return value;
}

function formatDate(d) {
  const diff = Date.now() - new Date(d).getTime();
  const days = Math.floor(diff / 86400000);
  if (days <= 0) return '今天';
  if (days === 1) return '昨天';
  if (days < 7) return `${days} 天前`;
  if (days < 30) return `${Math.floor(days / 7)} 周前`;
  return `${Math.floor(days / 30)} 个月前`;
}

function mapReview(row, { reveal = false, uid = null } = {}) {
  const hidden = Number(row.hidden) === 1;
  if (hidden && !reveal) {
    return {
      id: String(row.id),
      hidden: true,
      dislikes: Number(row.dislikes),
      reason: row.hide_reason || '多位用户反馈内容与实际情况不符，已对所有用户隐藏',
    };
  }
  return {
    id: String(row.id),
    user: row.nickname || '随缘旅人',
    colorValue: row.avatar_color || '#5B8F72',
    text: row.content,
    dateLabel: formatDate(row.created_at),
    stars: Number(row.stars),
    verified: true,
    photos: parseJson(row.photos, []),
    likes: Number(row.likes),
    dislikes: Number(row.dislikes),
    hidden,
    mine: uid !== null && Number(row.user_id) === Number(uid),
  };
}

// ---------------------------------------------------------------- 健康检查
app.get('/api/health', wrap(async (_req, res) => {
  const [db, redis] = await Promise.all([healthCheck(), cacheHealth()]);
  res.json({
    ok: db,
    service: 'suiyuan-api',
    mysql: db,
    redis,
    fenceMeters: cfg.fenceMeters,
    hidePolicy: { dislikes: cfg.hideDislikes, ratio: cfg.hideRatio },
    time: new Date().toISOString(),
  });
}));

// ---------------------------------------------------------------- 匿名登录
app.post('/api/auth/device', wrap(async (req, res) => {
  const user = await ensureUser(req.body?.deviceId, req.body?.nickname);
  res.json({
    ok: true,
    token: signToken(user),
    user: { id: Number(user.id), nickname: user.nickname, avatarColor: user.avatar_color },
  });
}));

// ---------------------------------------------------------------- 账号注册 / 登录
// 手机号或自定义账号名都行：同一个接口，用 type 区分（auto = 按格式自动判断）。
// 手机号目前只做格式校验，短信验证码通道预留（phone_verified 字段），
// 接入短信服务商后在这里补一次验证码校验即可。
app.post('/api/auth/register', wrap(async (req, res) => {
  if (!await rateLimit(`register:${req.ip}`, 20, 3600)) {
    return fail(res, 429, '注册过于频繁，请稍后再试');
  }
  const { account, type, password, nickname } = req.body ?? {};

  // 已登录的游客注册时，把账号绑到当前记录上，保留其收藏 / 打卡 / 评价
  const payload = verifyToken((req.headers.authorization || '').replace('Bearer ', ''));

  const out = await createAccount({
    account, type, password, nickname, userId: payload?.uid ?? null,
  });
  if (out.error) return fail(res, out.status || 400, out.error);

  res.status(201).json({
    ok: true,
    token: signToken(out.user),
    user: publicUser(out.user),
  });
}));

app.post('/api/auth/login', wrap(async (req, res) => {
  const { account, password } = req.body ?? {};
  const key = String(account ?? '').trim().toLowerCase() || 'empty';
  // 同一账号 10 分钟内最多 10 次，同一 IP 40 次，挡住撞库与暴力猜解
  if (!await rateLimit(`login:${key}`, 10, 600)) {
    return fail(res, 429, '尝试次数过多，请 10 分钟后再试');
  }
  if (!await rateLimit(`login-ip:${req.ip}`, 40, 600)) {
    return fail(res, 429, '请求过于频繁，请稍后再试');
  }

  const out = await loginWithPassword({ account, password });
  if (out.error) {
    return res.status(out.status || 401).json({
      ok: false, message: out.error, code: out.code,
    });
  }
  res.json({
    ok: true,
    token: signToken(out.user),
    user: publicUser(out.user),
  });
}));

/** 注册前检查账号名是否可用，避免填完一堆信息才被拒 */
app.get('/api/auth/available', wrap(async (req, res) => {
  const checked = validateAccount(req.query.account, req.query.type || 'auto');
  if (checked.error) return res.json({ ok: true, available: false, message: checked.error });
  const taken = await userExists(checked.type, checked.value);
  res.json({
    ok: true,
    available: !taken,
    type: checked.type,
    message: taken
      ? (checked.type === 'phone' ? '该手机号已注册，可直接登录' : '该账号名已被占用')
      : '可以使用',
  });
}));

app.post('/api/auth/logout', authRequired, wrap(async (req, res) => {
  await revokeToken(req.user);
  res.json({ ok: true, message: '已退出登录' });
}));

/** 当前账号信息 + 使用统计 */
app.get('/api/auth/me', authRequired, wrap(async (req, res) => {
  const [user, checkins, reviews, favorites] = await Promise.all([
    queryOne('SELECT * FROM users WHERE id = ?', [req.user.uid]),
    queryOne('SELECT COUNT(*) AS n FROM checkins WHERE user_id = ?', [req.user.uid]),
    queryOne('SELECT COUNT(*) AS n FROM reviews WHERE user_id = ?', [req.user.uid]),
    queryOne('SELECT COUNT(*) AS n FROM favorites WHERE user_id = ?', [req.user.uid]),
  ]);
  if (!user) return fail(res, 404, '账号不存在');
  res.json({
    ok: true,
    user: publicUser(user),
    stats: {
      checkins: Number(checkins?.n || 0),
      reviews: Number(reviews?.n || 0),
      favorites: Number(favorites?.n || 0),
    },
  });
}));

/** 修改密码：要求旧密码，成功后其他设备的 token 仍有效（jti 粒度） */
app.post('/api/auth/password', authRequired, wrap(async (req, res) => {
  const { oldPassword, newPassword } = req.body ?? {};
  const pwError = validatePassword(newPassword);
  if (pwError) return fail(res, 400, pwError);
  const user = await queryOne('SELECT * FROM users WHERE id = ?', [req.user.uid]);
  if (!user?.password_hash) return fail(res, 400, '当前账号还没设置密码');
  if (!await verifyPassword(oldPassword, user.password_hash)) {
    return fail(res, 401, '原密码不正确');
  }
  if (await verifyPassword(newPassword, user.password_hash)) {
    return fail(res, 400, '新密码不能与原密码相同');
  }
  await query('UPDATE users SET password_hash = ? WHERE id = ?',
    [await hashPassword(newPassword), req.user.uid]);
  res.json({ ok: true, message: '密码已更新' });
}));

/** 修改昵称 / 个性签名 */
app.put('/api/auth/profile', authRequired, wrap(async (req, res) => {
  const nickname = req.body?.nickname === undefined
    ? undefined : String(req.body.nickname).trim().slice(0, 16);
  const bio = req.body?.bio === undefined
    ? undefined : String(req.body.bio).trim().slice(0, 60);
  if (nickname !== undefined && !nickname) return fail(res, 400, '昵称不能为空');
  const sets = [];
  const params = [];
  if (nickname !== undefined) { sets.push('nickname = ?'); params.push(nickname); }
  if (bio !== undefined) { sets.push('bio = ?'); params.push(bio); }
  if (!sets.length) return fail(res, 400, '没有需要更新的字段');
  params.push(req.user.uid);
  await query(`UPDATE users SET ${sets.join(', ')} WHERE id = ?`, params);
  const user = await queryOne('SELECT * FROM users WHERE id = ?', [req.user.uid]);
  res.json({ ok: true, user: publicUser(user) });
}));

// ---------------------------------------------------------------- 周边点位
app.get('/api/spots/nearby', wrap(async (req, res) => {
  const lat = Number(req.query.lat);
  const lng = Number(req.query.lng);
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
    return fail(res, 400, 'lat / lng 必填');
  }
  const radius = Math.min(Number(req.query.radius) || 30000, 50000);
  const type = req.query.type || 'all';
  const freeOnly = req.query.freeOnly === '1' || req.query.freeOnly === 'true';
  const parkingOnly = req.query.parkingOnly === '1' || req.query.parkingOnly === 'true';
  const sort = req.query.sort || 'rating';

  const cacheKey = `nearby:${lat.toFixed(3)}:${lng.toFixed(3)}:${radius}:${type}:${freeOnly}:${parkingOnly}:${sort}`;
  const cached = await cacheGet(cacheKey);
  if (cached) return res.json({ ok: true, spots: cached, cached: true });

  const rows = await query('SELECT * FROM spots');
  let items = rows.map((row) => ({
    row,
    distance: haversineMeters(lat, lng, Number(row.latitude), Number(row.longitude)),
  }));
  items = items.filter((it) => it.distance <= radius);
  if (type !== 'all') items = items.filter((it) => it.row.type === type);
  if (freeOnly) items = items.filter((it) => Number(it.row.is_free) === 1);

  const withParking = await Promise.all(items.map(async (it) => ({
    ...it,
    parking: await getParking(it.row.id),
  })));
  if (parkingOnly) {
    for (let i = withParking.length - 1; i >= 0; i--) {
      const p = withParking[i].parking;
      if (!p || p.available <= 0) withParking.splice(i, 1);
    }
  }

  if (sort === 'distance') {
    withParking.sort((a, b) => a.distance - b.distance);
  } else if (sort === 'random') {
    withParking.sort((a, b) => (a.row.id < b.row.id ? -1 : 1));
  } else {
    withParking.sort((a, b) => Number(b.row.rating) - Number(a.row.rating) || a.distance - b.distance);
  }

  const spots = withParking.map((it) => ({
    ...mapSpot(it.row, Math.round(it.distance)),
    parking: it.parking,
  }));
  await cacheSet(cacheKey, spots, 60);
  res.json({ ok: true, spots, cached: false });
}));

// ---------------------------------------------------------------- 点位详情
app.get('/api/spots/:id', wrap(async (req, res) => {
  const row = await queryOne('SELECT * FROM spots WHERE id = ?', [req.params.id]);
  if (!row) return fail(res, 404, '点位不存在');
  const [parking, distribution] = await Promise.all([
    getParking(row.id),
    queryOne('SELECT * FROM v_rating_distribution WHERE spot_id = ?', [row.id]),
  ]);
  res.json({
    ok: true,
    spot: { ...mapSpot(row), parking },
    distribution: distribution
      ? {
          total: Number(distribution.total),
          stars: [5, 4, 3, 2, 1].map((_, i) => Number(distribution[`s${5 - i}`])),
          average: Number(distribution.avg_rating),
        }
      : { total: 0, stars: [0, 0, 0, 0, 0], average: Number(row.rating) },
  });
}));

// ---------------------------------------------------------------- 评价列表
app.get('/api/spots/:id/reviews', wrap(async (req, res) => {
  const filter = req.query.filter || 'all';
  const reveal = req.query.reveal === '1';
  let sql = `SELECT r.*, u.nickname, u.avatar_color
             FROM reviews r JOIN users u ON u.id = r.user_id
             WHERE r.spot_id = ?`;
  const params = [req.params.id];
  if (filter === 'photo') sql += ' AND r.photos IS NOT NULL AND JSON_LENGTH(r.photos) > 0';
  if (filter === 'verified') sql += ' AND r.checkin_id IS NOT NULL';
  if (filter === 'latest') sql += ' AND r.created_at >= DATE_SUB(NOW(), INTERVAL 3 DAY)';
  sql += ' ORDER BY r.created_at DESC LIMIT 100';

  const rows = await query(sql, params);
  let uid = null;
  const header = req.headers.authorization || '';
  if (header.startsWith('Bearer ')) {
    uid = verifyToken(header.slice(7))?.uid ?? null;
  }
  const reviews = rows.map((r) => mapReview(r, { reveal, uid }));
  res.json({
    ok: true,
    reviews,
    hiddenCount: rows.filter((r) => Number(r.hidden) === 1).length,
    policy: { hideDislikes: cfg.hideDislikes, hideRatio: cfg.hideRatio },
  });
}));

// ---------------------------------------------------------------- 实时车位
app.get('/api/parking/:spotId', wrap(async (req, res) => {
  const parking = await getParking(req.params.spotId);
  if (!parking) return fail(res, 404, '该点位没有停车位数据');
  res.json({ ok: true, parking });
}));

// 生产环境这里应只允许场地方 IoT / 运营账号调用，避免随意篡改余位
app.put('/api/parking/:spotId', authRequired, wrap(async (req, res) => {
  const available = Number(req.body?.available);
  if (!Number.isFinite(available) || available < 0) {
    return fail(res, 400, 'available 非法');
  }
  const current = await queryOne('SELECT total FROM parking_status WHERE spot_id = ?', [req.params.spotId]);
  if (!current) return fail(res, 404, '该点位没有停车位数据');
  const value = Math.min(Math.round(available), Number(current.total));
  await query('UPDATE parking_status SET available = ?, source = ? WHERE spot_id = ?',
    [value, req.body?.source === 'iot' ? 'iot' : 'crowd', req.params.spotId]);
  await query(
    'INSERT INTO parking_reports (spot_id, user_id, available, source) VALUES (?, ?, ?, ?)',
    [req.params.spotId, req.user.uid, value, req.body?.source === 'iot' ? 'iot' : 'crowd'],
  );
  await cacheDel(`parking:${req.params.spotId}`);
  res.json({ ok: true, parking: await getParking(req.params.spotId) });
}));

// ---------------------------------------------------------------- 打卡（服务端权威校验）
app.post('/api/checkins', authRequired, wrap(async (req, res) => {
  const { spotId, location, nonce } = req.body || {};
  if (!spotId) return fail(res, 400, 'spotId 必填');
  if (!await consumeNonce(nonce)) return fail(res, 409, '重复请求');
  if (!await rateLimit(`checkin:${req.user.uid}:${new Date().toISOString().slice(0, 10)}`, 20, 86400)) {
    return fail(res, 429, '今日打卡次数过多');
  }

  const spot = await queryOne('SELECT * FROM spots WHERE id = ?', [spotId]);
  if (!spot) return fail(res, 404, '点位不存在');

  const existing = await queryOne(
    'SELECT proof_code, distance_m FROM checkins WHERE user_id = ? AND spot_id = ? AND checkin_date = CURDATE()',
    [req.user.uid, spotId],
  );
  if (existing) {
    return res.json({
      ok: true, approved: true, already: true,
      proofCode: existing.proof_code,
      distance: Number(existing.distance_m),
      reason: '今天已经打过卡了',
    });
  }

  const last = await queryOne(
    'SELECT latitude, longitude, created_at FROM checkins WHERE user_id = ? ORDER BY created_at DESC LIMIT 1',
    [req.user.uid],
  );
  const verdict = evaluateCheckin({ spot, location, lastCheckin: last });
  if (!verdict.approved) {
    return res.json({
      ok: true, approved: false, reason: verdict.reason,
      distance: verdict.distance, flags: verdict.flags,
    });
  }

  const proofCode = `CI${crypto.randomBytes(5).toString('hex').toUpperCase()}`;
  await query(
    `INSERT INTO checkins
      (proof_code, user_id, spot_id, checkin_date, latitude, longitude, accuracy,
       distance_m, location_time, location_type, client_ip, risk_flags)
     VALUES (?, ?, ?, CURDATE(), ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      proofCode, req.user.uid, spotId,
      Number(location.latitude), Number(location.longitude),
      Number(location.accuracy ?? 0), verdict.distance,
      String(location.locationTime ?? ''), String(location.locationType ?? ''),
      (req.headers['x-forwarded-for'] || req.socket.remoteAddress || '').toString().slice(0, 64),
      JSON.stringify(verdict.flags),
    ],
  );
  res.json({
    ok: true, approved: true, proofCode,
    distance: verdict.distance, reason: verdict.reason, serverVerified: true,
  });
}));

// ---------------------------------------------------------------- 写评价（必须持打卡凭证）
app.post('/api/reviews', authRequired, wrap(async (req, res) => {
  const { spotId, stars, content, photos = [] } = req.body || {};
  const star = Number(stars);
  const text = String(content ?? '').trim();
  if (!Number.isInteger(star) || star < 1 || star > 5) return fail(res, 400, '评分必须为 1–5 星');
  if (text.length < 5) return fail(res, 400, '评价至少 5 个字');
  if (text.length > 500) return fail(res, 400, '评价最多 500 字');

  const checkin = await queryOne(
    'SELECT id FROM checkins WHERE user_id = ? AND spot_id = ? AND checkin_date = CURDATE()',
    [req.user.uid, spotId],
  );
  if (!checkin) return fail(res, 403, '需要先到达景点并通过定位打卡才能评价');

  const result = await transaction(async (conn) => {
    const [ins] = await conn.execute(
      `INSERT INTO reviews (spot_id, user_id, checkin_id, stars, content, photos)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [spotId, req.user.uid, checkin.id, star, text, JSON.stringify(photos.slice(0, 4))],
    );
    await conn.execute(
      `UPDATE spots
       SET rating = ROUND((rating * rating_count + ?) / (rating_count + 1), 1),
           rating_count = rating_count + 1
       WHERE id = ?`,
      [star, spotId],
    );
    return ins.insertId;
  });
  await cacheDel(`spot:${spotId}`, `reviews:${spotId}`);
  const row = await queryOne(
    `SELECT r.*, u.nickname, u.avatar_color FROM reviews r
     JOIN users u ON u.id = r.user_id WHERE r.id = ?`,
    [result],
  );
  res.json({ ok: true, review: mapReview(row, { uid: req.user.uid }) });
}));

// ---------------------------------------------------------------- 赞 / 拉踩 + 自动隐藏
app.post('/api/reviews/:id/vote', authRequired, wrap(async (req, res) => {
  const vote = req.body?.vote;
  if (vote !== 'up' && vote !== 'down') return fail(res, 400, 'vote 必须为 up 或 down');
  const reviewId = Number(req.params.id);
  if (!Number.isInteger(reviewId)) return fail(res, 400, '评价 id 非法');

  const outcome = await transaction(async (conn) => {
    const [rows] = await conn.execute('SELECT * FROM reviews WHERE id = ? FOR UPDATE', [reviewId]);
    const review = rows[0];
    if (!review) return null;
    const [existing] = await conn.execute(
      'SELECT vote FROM review_votes WHERE review_id = ? AND user_id = ?',
      [reviewId, req.user.uid],
    );
    let likes = Number(review.likes);
    let dislikes = Number(review.dislikes);
    let active = true;

    if (existing.length && existing[0].vote === vote) {
      // 再点一次 = 撤回
      await conn.execute('DELETE FROM review_votes WHERE review_id = ? AND user_id = ?',
        [reviewId, req.user.uid]);
      if (vote === 'up') likes = Math.max(0, likes - 1);
      else dislikes = Math.max(0, dislikes - 1);
      active = false;
    } else if (existing.length) {
      // 改投：先扣掉原来那一票
      const old = existing[0].vote;
      if (old === 'up') likes = Math.max(0, likes - 1);
      else dislikes = Math.max(0, dislikes - 1);
      await conn.execute('UPDATE review_votes SET vote = ? WHERE review_id = ? AND user_id = ?',
        [vote, reviewId, req.user.uid]);
      if (vote === 'up') likes += 1;
      else dislikes += 1;
    } else {
      await conn.execute('INSERT INTO review_votes (review_id, user_id, vote) VALUES (?, ?, ?)',
        [reviewId, req.user.uid, vote]);
      if (vote === 'up') likes += 1;
      else dislikes += 1;
    }

    const wasHidden = Number(review.hidden) === 1;
    const hidden = shouldHideReview(likes, dislikes);
    if (hidden !== wasHidden) {
      await conn.execute(
        'UPDATE reviews SET hidden = ?, hidden_at = ?, hide_reason = ? WHERE id = ?',
        [hidden ? 1 : 0, hidden ? new Date() : null,
          hidden ? '多位用户反馈与现场不符' : null, reviewId],
      );
      if (hidden) {
        await conn.execute(
          'INSERT INTO review_hide_events (review_id, trigger_dislikes, likes_at_trigger, action) VALUES (?, ?, ?, ?)',
          [reviewId, dislikes, likes, 'hide'],
        );
      } else {
        await conn.execute(
          'INSERT INTO review_hide_events (review_id, trigger_dislikes, likes_at_trigger, action) VALUES (?, ?, ?, ?)',
          [reviewId, dislikes, likes, 'restore'],
        );
      }
    }
    await conn.execute('UPDATE reviews SET likes = ?, dislikes = ? WHERE id = ?',
      [likes, dislikes, reviewId]);
    return { likes, dislikes, hidden, wasHidden, active, becameHidden: hidden && !wasHidden };
  });

  if (!outcome) return fail(res, 404, '评价不存在');
  res.json({
    ok: true, ...outcome,
    message: outcome.becameHidden ? '多人反馈不实，这条评价已自动隐藏' : '已记录你的反馈',
  });
}));

// ---------------------------------------------------------------- 收藏 / 我的
app.get('/api/me', authRequired, wrap(async (req, res) => {
  const [user, checkins, reviews, favorites] = await Promise.all([
    queryOne('SELECT * FROM users WHERE id = ?', [req.user.uid]),
    queryOne('SELECT COUNT(*) AS n FROM checkins WHERE user_id = ?', [req.user.uid]),
    queryOne('SELECT COUNT(*) AS n FROM reviews WHERE user_id = ?', [req.user.uid]),
    queryOne('SELECT COUNT(*) AS n FROM favorites WHERE user_id = ?', [req.user.uid]),
  ]);
  res.json({
    ok: true,
    user: publicUser(user),
    stats: { checkins: Number(checkins?.n || 0), reviews: Number(reviews?.n || 0), favorites: Number(favorites?.n || 0) },
  });
}));

app.get('/api/me/favorites', authRequired, wrap(async (req, res) => {
  const rows = await query(
    `SELECT s.* FROM favorites f JOIN spots s ON s.id = f.spot_id
     WHERE f.user_id = ? ORDER BY f.created_at DESC`, [req.user.uid],
  );
  res.json({ ok: true, spots: rows.map((r) => mapSpot(r)) });
}));

app.post('/api/me/favorites/:spotId', authRequired, wrap(async (req, res) => {
  await query('INSERT IGNORE INTO favorites (user_id, spot_id) VALUES (?, ?)',
    [req.user.uid, req.params.spotId]);
  res.json({ ok: true, favorite: true });
}));

app.delete('/api/me/favorites/:spotId', authRequired, wrap(async (req, res) => {
  await query('DELETE FROM favorites WHERE user_id = ? AND spot_id = ?',
    [req.user.uid, req.params.spotId]);
  res.json({ ok: true, favorite: false });
}));

// ---------------------------------------------------------------- 兜底
app.use((_req, res) => fail(res, 404, '接口不存在'));
app.use((err, _req, res, _next) => {
  console.error('[error]', err);
  res.status(500).json({
    ok: false,
    message: '服务内部错误',
    detail: process.env.NODE_ENV === 'development' ? String(err.message) : undefined,
  });
});

app.listen(cfg.port, () => {
  console.log(`随缘旅行 API 已启动: http://127.0.0.1:${cfg.port}`);
  console.log(`MySQL ${cfg.db.host}:${cfg.db.port}/${cfg.db.database} · Redis ${cfg.redis.host}:${cfg.redis.port}${cfg.redis.prefix}`);
});
