import { randomBytes, scrypt, timingSafeEqual } from 'node:crypto';

const saltBytes = 16;
const keyBytes = 64;

function deriveKey(secret: string, salt: Buffer): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    scrypt(secret, salt, keyBytes, (error, key) => {
      if (error) reject(error);
      else resolve(key);
    });
  });
}

export async function hashSecret(secret: string): Promise<string> {
  const salt = randomBytes(saltBytes);
  const key = await deriveKey(secret, salt);
  return `scrypt$${salt.toString('base64url')}$${key.toString('base64url')}`;
}

export async function verifySecret(secret: string, encodedHash: string): Promise<boolean> {
  const [algorithm, saltText, keyText, extra] = encodedHash.split('$');
  if (algorithm !== 'scrypt' || !saltText || !keyText || extra !== undefined) return false;
  try {
    const salt = Buffer.from(saltText, 'base64url');
    const expected = Buffer.from(keyText, 'base64url');
    if (salt.length !== saltBytes || expected.length !== keyBytes) return false;
    const actual = await deriveKey(secret, salt);
    return timingSafeEqual(expected, actual);
  } catch {
    return false;
  }
}
