import { query, queryOne } from './db.js';
import { hashPassword, verifyPassword } from './password.js';

/** 中国大陆手机号 */
export const PHONE_RE = /^1[3-9]\d{9}$/;
/** 自定义账号名：3~20 位，字母 / 数字 / 下划线 / 汉字 */
export const USERNAME_RE = /^[A-Za-z0-9_\u4e00-\u9fa5]{3,20}$/;

/** 预留名：避免冒充官方或产生歧义 */
const RESERVED = new Set([
  'admin', 'root', 'suiyuan', 'official', 'support', 'service',
  '客服', '官方', '管理员', '随缘旅行', '随缘',
]);

export function maskPhone(phone) {
  const p = String(phone || '');
  if (!PHONE_RE.test(p)) return '';
  return `${p.slice(0, 3)}****${p.slice(7)}`;
}

export function validatePassword(pw) {
  const s = String(pw ?? '');
  if (s.length < 8 || s.length > 64) return '密码需 8~64 位';
  if (!/[A-Za-z]/.test(s) || !/\d/.test(s)) return '密码需同时包含字母和数字';
  return null;
}

/**
 * 校验注册账号。
 * @param {string} account 手机号或自定义账号名
 * @param {'phone'|'username'|'auto'} type
 */
export function validateAccount(account, type = 'auto') {
  const value = String(account ?? '').trim();
  if (!value) return { error: '请输入手机号或账号名' };

  const asPhone = PHONE_RE.test(value);
  const wantsPhone = type === 'phone' || (type === 'auto' && asPhone);

  if (wantsPhone) {
    if (!asPhone) return { error: '手机号格式不正确（11 位，1 开头）' };
    return { value, type: 'phone' };
  }

  if (!USERNAME_RE.test(value)) {
    return { error: '账号名需 3~20 位，仅支持字母、数字、下划线、汉字' };
  }
  if (/^\d+$/.test(value)) {
    return { error: '账号名不能全是数字，否则无法与手机号区分' };
  }
  if (RESERVED.has(value.toLowerCase())) {
    return { error: '该账号名已被系统保留，换一个吧' };
  }
  return { value, type: 'username' };
}

export function normalizeNickname(nickname, account, type) {
  const raw = String(nickname ?? '').trim();
  if (raw) return raw.slice(0, 16);
  if (type === 'phone') return `旅人${account.slice(-4)}`;
  return account.slice(0, 16);
}

/** 登录时判断这是手机号还是账号名 */
export function detectAccountType(account) {
  const value = String(account ?? '').trim();
  return PHONE_RE.test(value) ? 'phone' : 'username';
}

export async function findUserByAccount(account) {
  const value = String(account ?? '').trim();
  if (!value) return null;
  if (PHONE_RE.test(value)) {
    return queryOne('SELECT * FROM users WHERE phone = ? LIMIT 1', [value]);
  }
  return queryOne('SELECT * FROM users WHERE username = ? LIMIT 1', [value]);
}

export async function userExists(type, value) {
  const col = type === 'phone' ? 'phone' : 'username';
  const row = await queryOne(
    `SELECT id FROM users WHERE ${col} = ? LIMIT 1`, [value],
  );
  return Boolean(row);
}

/** 注册：手机号或账号名二选一，密码用 scrypt 存哈希。
 *
 * [userId] 传入当前游客账号时，把账号绑到这条记录上而不是新建，
 * 这样游客期间的收藏 / 打卡 / 评价不会因为注册而丢失。
 */
export async function createAccount({ account, type = 'auto', password, nickname, userId = null }) {
  const checked = validateAccount(account, type);
  if (checked.error) return { error: checked.error, status: 400 };

  const pwError = validatePassword(password);
  if (pwError) return { error: pwError, status: 400 };

  if (await userExists(checked.type, checked.value)) {
    return {
      error: checked.type === 'phone' ? '该手机号已注册，可直接登录' : '该账号名已被占用，换一个吧',
      status: 409,
    };
  }

  const hash = await hashPassword(password);
  const nick = normalizeNickname(nickname, checked.value, checked.type);
  const color = colorFor(checked.value);
  const phone = checked.type === 'phone' ? checked.value : null;
  const username = checked.type === 'username' ? checked.value : null;

  // 游客升级为正式账号：保留原有 id（连带收藏、打卡、评价）
  if (userId) {
    const guest = await queryOne('SELECT * FROM users WHERE id = ?', [userId]);
    if (guest && !guest.phone && !guest.username) {
      await query(
        `UPDATE users
            SET phone = ?, username = ?, password_hash = ?, nickname = ?,
                avatar_color = ?, last_login_at = NOW()
          WHERE id = ?`,
        [phone, username, hash, nick, color, userId],
      );
      return { user: await queryOne('SELECT * FROM users WHERE id = ?', [userId]) };
    }
  }

  try {
    const result = await query(
      `INSERT INTO users (phone, username, password_hash, nickname, avatar_color, last_login_at)
       VALUES (?, ?, ?, ?, ?, NOW())`,
      [phone, username, hash, nick, color],
    );
    const row = await queryOne('SELECT * FROM users WHERE id = ?', [result.insertId]);
    return { user: row };
  } catch (err) {
    // 唯一索引兜住并发下的重复注册
    if (err?.code === 'ER_DUP_ENTRY') {
      return { error: '该账号已被注册，换个账号名试试', status: 409 };
    }
    throw err;
  }
}

/** 密码登录：手机号 / 账号名都支持 */
export async function loginWithPassword({ account, password }) {
  const value = String(account ?? '').trim();
  if (!value) return { error: '请输入手机号或账号名', status: 400 };
  if (!password) return { error: '请输入密码', status: 400 };

  const user = await findUserByAccount(value);
  // 不区分「账号不存在」和「密码错误」的提示语，避免账号枚举；
  // 但为了可用性，这里仍然给一次明确提示（App 端会引导去注册）。
  if (!user) return { error: '账号不存在，请先注册', status: 401, code: 'NO_ACCOUNT' };
  if (!user.password_hash) {
    return { error: '该账号还没设置密码，请用手机号/账号名注册一个', status: 401, code: 'NO_PASSWORD' };
  }
  if (user.status === 'banned') return { error: '账号已被限制使用', status: 403 };

  const ok = await verifyPassword(password, user.password_hash);
  if (!ok) return { error: '密码不正确', status: 401, code: 'BAD_PASSWORD' };

  await query('UPDATE users SET last_login_at = NOW() WHERE id = ?', [user.id]);
  return { user };
}

/** 对外输出的用户信息：不含密码哈希，手机号脱敏 */
export function publicUser(row) {
  if (!row) return null;
  return {
    id: Number(row.id),
    nickname: row.nickname,
    avatarColor: row.avatar_color || '#5B8F72',
    reputation: Number(row.reputation ?? 100),
    accountType: row.phone ? 'phone' : (row.username ? 'username' : 'guest'),
    username: row.username || null,
    phone: row.phone ? maskPhone(row.phone) : null,
    phoneVerified: Number(row.phone_verified ?? 0) === 1,
    isGuest: !row.phone && !row.username,
    createdAt: row.created_at || null,
  };
}

function colorFor(seed) {
  const colors = ['#5B8F72', '#C98A5B', '#6C86B8', '#9B72B0', '#4E9B96', '#C07171'];
  const sum = [...String(seed)].reduce((a, c) => a + c.charCodeAt(0), 0);
  return colors[Math.abs(sum) % colors.length];
}
