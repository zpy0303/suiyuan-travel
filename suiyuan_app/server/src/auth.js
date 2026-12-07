import crypto from 'node:crypto';
import jwt from 'jsonwebtoken';
import { query, queryOne } from './db.js';
import { cfg } from './config.js';
import { redis } from './cache.js';

const COLORS = ['#5B8F72', '#C98A5B', '#6C86B8', '#9B72B0', '#4E9B96', '#C07171'];
const TOKEN_TTL = '30d';

export function signToken(user) {
  return jwt.sign(
    {
      uid: user.id,
      did: user.device_id || null,
      // jti 用于「退出登录」把这一枚 token 精确拉黑，
      // 而不是改密码把该用户所有设备都踢下线。
      jti: crypto.randomUUID(),
    },
    cfg.jwtSecret,
    { expiresIn: TOKEN_TTL },
  );
}

/** 匿名设备登录：游客模式用，首次出现即建号 */
export async function ensureUser(deviceId, nickname) {
  const id = String(deviceId || '').trim().slice(0, 64);
  if (!id) throw new Error('deviceId 不能为空');
  const color = COLORS[Math.abs([...id].reduce((a, c) => a + c.charCodeAt(0), 0)) % COLORS.length];
  await query(
    'INSERT IGNORE INTO users (device_id, nickname, avatar_color) VALUES (?, ?, ?)',
    [id, String(nickname || '随缘旅人').slice(0, 32), color],
  );
  return queryOne('SELECT * FROM users WHERE device_id = ?', [id]);
}

/** 可选鉴权场景（如查看评价时标记「我的评价」）使用，失败返回 null */
export function verifyToken(token) {
  try {
    return jwt.verify(token, cfg.jwtSecret);
  } catch {
    return null;
  }
}

function tokenFromRequest(req) {
  const header = req.headers.authorization || '';
  return header.startsWith('Bearer ') ? header.slice(7).trim() : '';
}

async function isRevoked(payload) {
  if (!payload?.jti) return false;
  try {
    return (await redis.exists(`deny:${payload.jti}`)) === 1;
  } catch {
    // Redis 不可用时宁可放行，也不能让所有人登录失败
    return false;
  }
}

/** 退出登录：把这枚 token 的 jti 写入黑名单，TTL 到它自然过期为止 */
export async function revokeToken(payload) {
  if (!payload?.jti) return false;
  const exp = Number(payload.exp || 0);
  const ttl = Math.max(1, exp - Math.floor(Date.now() / 1000));
  try {
    await redis.set(`deny:${payload.jti}`, '1', 'EX', ttl);
    return true;
  } catch {
    return false;
  }
}

export async function authRequired(req, res, next) {
  const token = tokenFromRequest(req);
  if (!token) return res.status(401).json({ ok: false, message: '缺少登录凭证' });
  const payload = verifyToken(token);
  if (!payload) {
    return res.status(401).json({ ok: false, message: '登录凭证无效或已过期' });
  }
  if (await isRevoked(payload)) {
    return res.status(401).json({ ok: false, message: '登录已失效，请重新登录' });
  }
  req.user = payload;
  return next();
}

/** 可从 token 解析出当前用户载荷（不代表已通过鉴权） */
export function currentPayload(req) {
  return verifyToken(tokenFromRequest(req));
}
