/**
 * 账号体系迁移：给已有的 users 表补上手机号 / 账号名 / 密码字段。
 *
 * 幂等：每一步都先查 information_schema，已存在就跳过，可以反复执行。
 * 用法：npm run migrate
 */
import { pool, query } from '../src/db.js';

async function columnExists(table, column) {
  const rows = await query(
    `SELECT 1 FROM information_schema.columns
     WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?`,
    [table, column],
  );
  return rows.length > 0;
}

async function indexExists(table, index) {
  const rows = await query(
    `SELECT 1 FROM information_schema.statistics
     WHERE table_schema = DATABASE() AND table_name = ? AND index_name = ?`,
    [table, index],
  );
  return rows.length > 0;
}

async function addColumn(name, ddl) {
  if (await columnExists('users', name)) {
    console.log(`  · ${name} 已存在，跳过`);
    return;
  }
  await query(`ALTER TABLE users ADD COLUMN ${ddl}`);
  console.log(`  ✓ 新增 ${name}`);
}

async function addUniqueIndex(name, ddl) {
  if (await indexExists('users', name)) {
    console.log(`  · 索引 ${name} 已存在，跳过`);
    return;
  }
  await query(`ALTER TABLE users ADD UNIQUE KEY ${ddl}`);
  console.log(`  ✓ 新增唯一索引 ${name}`);
}

async function main() {
  console.log('▶ 迁移 users 表（账号体系）');

  // 游客设备号改为可空：注册账号不再需要设备号
  // 注意 MySQL 的 information_schema 返回大写列名，必须用 AS 起别名，
  // 否则 row.is_nullable 永远是 undefined，会误判成「已经是可空」而跳过。
  const deviceCol = await query(
    `SELECT IS_NULLABLE AS nullable FROM information_schema.columns
     WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'device_id'`,
  );
  if (deviceCol[0]?.nullable === 'NO') {
    await query('ALTER TABLE users MODIFY device_id VARCHAR(64) NULL COMMENT \'设备唯一标识（游客）\'');
    console.log('  ✓ device_id 改为可空');
  } else {
    console.log('  · device_id 已是可空，跳过');
  }

  await addColumn('phone', "phone VARCHAR(20) NULL COMMENT '手机号账号'");
  await addColumn('username', "username VARCHAR(32) NULL COMMENT '自定义账号名'");
  await addColumn('password_hash', "password_hash VARCHAR(255) NULL COMMENT 'scrypt$N$r$p$salt$hash'");
  await addColumn('phone_verified', "phone_verified TINYINT(1) NOT NULL DEFAULT 0 COMMENT '手机号是否已验证'");
  await addColumn('bio', "bio VARCHAR(120) NOT NULL DEFAULT '' COMMENT '个性签名'");
  await addColumn('status', "status ENUM('active','banned') NOT NULL DEFAULT 'active'");
  await addColumn('last_login_at', 'last_login_at DATETIME NULL');

  await addUniqueIndex('uk_users_phone', 'uk_users_phone (phone)');
  await addUniqueIndex('uk_users_username', 'uk_users_username (username)');

  const [summary] = await query(
    `SELECT
       COUNT(*) AS total,
       SUM(phone IS NOT NULL) AS phone_users,
       SUM(username IS NOT NULL) AS username_users,
       SUM(password_hash IS NOT NULL) AS with_password
     FROM users`,
  );
  console.log(
    `  当前用户：${Number(summary.total)} 个（手机号 ${Number(summary.phone_users)} / 账号名 ${Number(summary.username_users)} / 已设密码 ${Number(summary.with_password)}）`,
  );
  console.log('✓ 迁移完成');
}

main()
  .catch((err) => {
    console.error('✗ 迁移失败：', err.message);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
