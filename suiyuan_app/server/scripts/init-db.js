// 建库 / 建表 / 灌演示数据，可重复执行。
// 用法： cd server && npm run init-db
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import mysql from 'mysql2/promise';
import { cfg } from '../src/config.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const conn = await mysql.createConnection({
  host: cfg.db.host,
  port: cfg.db.port,
  user: cfg.db.user,
  password: cfg.db.password,
  multipleStatements: true,
  charset: 'utf8mb4',
});

try {
  for (const file of ['src/schema.sql', 'src/seed.sql']) {
    const sql = fs.readFileSync(path.join(root, file), 'utf8');
    await conn.query(sql);
    console.log(`✓ 已执行 ${file}`);
  }
  const [tables] = await conn.query('SHOW TABLES FROM suiyuan_travel');
  const [[{ n }]] = await conn.query('SELECT COUNT(*) AS n FROM suiyuan_travel.spots');
  console.log(`✓ suiyuan_travel 现有 ${tables.length} 张表/视图，${n} 个点位`);
} finally {
  await conn.end();
}
