import crypto from 'node:crypto';
import { promisify } from 'node:util';

const scrypt = promisify(crypto.scrypt);

// scrypt 参数：N=16384 时单次约 40~80ms，能在「手机端可接受的登录延迟」和
// 「离线爆破成本」之间取平衡。参数会随哈希一起存库，将来调高不用洗数据。
const N = 16384;
const R = 8;
const P = 1;
const KEY_LEN = 32;

/**
 * 生成密码哈希，格式：scrypt$N$r$p$saltBase64$hashBase64
 * 用 Node 内置 crypto，不引入 bcrypt 之类需要编译的原生依赖。
 */
export async function hashPassword(plain) {
  const salt = crypto.randomBytes(16);
  const derived = await scrypt(String(plain), salt, KEY_LEN, { N, r: R, p: P });
  return [
    'scrypt', N, R, P,
    salt.toString('base64'),
    Buffer.from(derived).toString('base64'),
  ].join('$');
}

/** 校验密码；哈希格式不认识或校验异常一律按不通过处理 */
export async function verifyPassword(plain, stored) {
  try {
    if (!stored) return false;
    const parts = String(stored).split('$');
    if (parts.length !== 6 || parts[0] !== 'scrypt') return false;
    const [, n, r, p, saltB64, hashB64] = parts;
    const salt = Buffer.from(saltB64, 'base64');
    const expected = Buffer.from(hashB64, 'base64');
    const derived = Buffer.from(
      await scrypt(String(plain), salt, expected.length, {
        N: Number(n), r: Number(r), p: Number(p),
      }),
    );
    // 定长比较，避免按字节提前返回带来的时间侧信道
    return derived.length === expected.length &&
      crypto.timingSafeEqual(derived, expected);
  } catch {
    return false;
  }
}
