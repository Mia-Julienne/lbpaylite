import { describe, expect, test } from 'vitest';

import { hashPin, verifyPin } from './pin-hash.js';

describe('PIN hashing', () => {
  test('stores a salted scrypt hash and verifies the PIN', async () => {
    const encodedHash = await hashPin('1234');

    expect(encodedHash.startsWith('scrypt$')).toBe(true);
    await expect(verifyPin('1234', encodedHash)).resolves.toBe(true);
    await expect(verifyPin('4321', encodedHash)).resolves.toBe(false);
  });

  test('uses a fresh random salt for every hash', async () => {
    const firstHash = await hashPin('1234');
    const secondHash = await hashPin('1234');

    expect(firstHash).not.toBe(secondHash);
  });
});
