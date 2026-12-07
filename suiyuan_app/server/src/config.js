import 'dotenv/config';

const num = (v, fallback) => (v === undefined || v === '' ? fallback : Number(v));

export const cfg = {
  db: {
    host: process.env.DB_HOST || '127.0.0.1',
    port: num(process.env.DB_PORT, 3306),
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'suiyuan_travel',
  },
  redis: {
    host: process.env.REDIS_HOST || '127.0.0.1',
    port: num(process.env.REDIS_PORT, 6379),
    password: process.env.REDIS_PASSWORD || undefined,
    prefix: process.env.REDIS_KEY_PREFIX || 'suiyuan:',
  },
  port: num(process.env.PORT, 8080),
  jwtSecret: process.env.JWT_SECRET || 'dev-only-change-me',

  fenceMeters: num(process.env.FENCE_METERS, 200),
  maxAccuracyMeters: num(process.env.MAX_ACCURACY_METERS, 50),
  maxLocationAgeSeconds: num(process.env.MAX_LOCATION_AGE_SECONDS, 120),
  maxSpeedKmh: num(process.env.MAX_SPEED_KMH, 180),

  hideDislikes: num(process.env.HIDE_DISLIKES, 20),
  hideRatio: num(process.env.HIDE_RATIO, 0.8),
};

// 上线前必须换掉默认 JWT_SECRET，否则会话可被伪造
if (cfg.jwtSecret === 'dev-only-change-me') {
  console.warn('[warn] JWT_SECRET 仍为默认值，请在 .env 中设置强随机值');
}
