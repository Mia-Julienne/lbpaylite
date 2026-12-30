import { hashSecret, verifySecret } from './secret-hash.js';

export async function hashPin(pin: string): Promise<string> {
  if (!/^\d{4}$/.test(pin)) throw new Error('PIN must contain exactly four digits.');
  return hashSecret(pin);
}

export async function verifyPin(pin: string, encodedHash: string): Promise<boolean> {
  if (!/^\d{4}$/.test(pin)) return false;
  return verifySecret(pin, encodedHash);
}
