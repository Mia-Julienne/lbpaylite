import { describe, expect, test } from 'vitest';

import { pinLockSeconds } from './pin-verification.js';

describe('PIN lock backoff', () => {
  test('locks after every fourth failed attempt and doubles to 15 minutes', () => {
    expect(pinLockSeconds(3)).toBeNull();
    expect(pinLockSeconds(4)).toBe(60);
    expect(pinLockSeconds(8)).toBe(120);
    expect(pinLockSeconds(12)).toBe(240);
    expect(pinLockSeconds(16)).toBe(480);
    expect(pinLockSeconds(20)).toBe(900);
    expect(pinLockSeconds(24)).toBe(900);
  });
});
