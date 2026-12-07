import mysql from 'mysql2/promise';
import { cfg } from './config.js';

export const pool = mysql.createPool({
  ...cfg.db,
  waitForConnections: true,
  connectionLimit: 10,
  maxIdle: 5,
  idleTimeout: 30000,
  charset: 'utf8mb4',
  timezone: '+08:00',
  // JSON 列统一以字符串返回，交给 parseJson 处理，避免不同驱动版本行为差异
  jsonStrings: true,
});

export async function query(sql, params = []) {
  const [rows] = await pool.execute(sql, params);
  return rows;
}

export async function queryOne(sql, params = []) {
  const rows = await query(sql, params);
  return rows[0] ?? null;
}

/** 在事务里执行 fn(conn)，fn 内用 conn.execute */
export async function transaction(fn) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const result = await fn(conn);
    await conn.commit();
    return result;
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

export function parseJson(value, fallback) {
  if (value == null || value === '') return fallback;
  if (typeof value === 'object') return value;
  try {
    return JSON.parse(value);
  } catch {
    return fallback;
  }
}

export async function healthCheck() {
  const row = await queryOne('SELECT 1 AS ok');
  return row?.ok === 1;
}
