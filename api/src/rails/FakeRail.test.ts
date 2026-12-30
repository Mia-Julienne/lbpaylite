import { describe, expect, it } from 'vitest';
import { FakeRail } from './FakeRail.js';

describe('FakeRail', () => {
  const input = (amount: bigint, externalReference: string) => ({
    amount,
    phone: '237670000000',
    description: 'test transfer',
    externalReference,
  });

  it('succeeds when the amount ends in 00', async () => {
    const rail = new FakeRail();
    const result = await rail.collect(input(1200n, 'success-1'));
    expect(result.operator).toBe('mtn');
    expect((await rail.status(result.railReference)).status).toBe('success');
  });

  it('fails when the amount ends in 13 and returns an error code', async () => {
    const rail = new FakeRail();
    const result = await rail.payout(input(1113n, 'failed-1'));
    expect(await rail.status(result.railReference)).toEqual({
      status: 'failed',
      errorCode: 'FAKE_DECLINED',
      amount: 1113n,
      operator: 'mtn',
    });
  });

  it('stays pending when the amount ends in 77 and accepts a simulated webhook', async () => {
    const rail = new FakeRail();
    const result = await rail.collect(input(177n, 'pending-1'));
    expect((await rail.status(result.railReference)).status).toBe('pending');
    const webhook = rail.simulateWebhook(result.railReference, 'success');
    await expect(rail.verifyWebhook(webhook)).resolves.toMatchObject({
      externalReference: 'pending-1',
      status: 'success',
      amount: 177n,
    });
  });

  it('maps current Cameroon allocation prefixes and excludes Nexttel', () => {
    const rail = new FakeRail();
    expect(rail.detectNetwork('237680000000')).toBe('mtn');
    expect(rail.detectNetwork('237684000000')).toBeNull();
    expect(rail.detectNetwork('237686000000')).toBe('orange');
  });
});
