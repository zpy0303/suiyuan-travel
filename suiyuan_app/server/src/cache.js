import Redis from 'ioredis';
import { cfg } from './config.js';

// Redis 是共享实例：所有 key 都带 suiyuan: 前缀，且一律设置 TTL，
// 避免与服务器上其他业务冲突或留下永久脏数据。
export const redis = new Redis({
  host: cfg.redis.host,
  port: cfg.redis.port,
  password: cfg.redis.password,
  // ioredis 的选项名是 keyPrefix（不是 prefix），共享实例上必须隔离命名空间
  keyPrefix: cfg.redis.prefix,
  lazyConnect: false,
  maxRetriesPerRequest: 2,
  enableOfflineQueue: false,
  retryStrategy: (times) => Math.min(times * 200, 2000),
});

redis.on('error', (err) => console.error('[redis]', err.message));

export async function cacheGet(key) {
  try {
    const raw = await redis.get(key);
    return raw ? JSON.parse(raw) : null;
  } catch {
    return null;
  }
}

export async function cacheSet(key, value, ttlSeconds = 60) {
  try {
    await redis.set(key, JSON.stringify(value), 'EX', ttlSeconds);
  } catch {
    // 缓存不可用时降级为直读数据库，不影响主流程
  }
}

export async function cacheDel(...keys) {
  try {
    if (keys.length) await redis.del(...keys);
  } catch {
    // ignore
  }
}

/** nonce 防重放：同一随机串 5 分钟内只能使用一次 */
export async function consumeNonce(nonce) {
  if (!nonce) return true;
  try {
    const res = await redis.set(`nonce:${nonce}`, '1', 'EX', 300, 'NX');
    return res === 'OK';
  } catch {
    return true;
  }
}

/** 简单限流：key 在 windowSeconds 内最多 limit 次 */
export async function rateLimit(key, limit, windowSeconds) {
  try {
    const current = await redis.incr(`rate:${key}`);
    if (current === 1) await redis.expire(`rate:${key}`, windowSeconds);
    return current <= limit;
  } catch {
    return true;
  }
}

export async function cacheHealth() {
  try {
    return (await redis.ping()) === 'PONG';
  } catch {
    return false;
  }
}
