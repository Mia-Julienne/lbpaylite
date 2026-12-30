import 'dotenv/config';
import { describe, expect, it } from 'vitest';
import { CampayRail } from './CampayRail.js';

const phone = process.env.CAMPAY_TEST_PHONE;
const ready = Boolean(
  process.env.RUN_CAMPAY_SANDBOX === 'true' &&
  phone &&
    process.env.CAMPAY_BASE_URL?.includes('demo.campay.net') &&
    process.env.CAMPAY_USERNAME &&
    process.env.CAMPAY_PASSWORD &&
    process.env.CAMPAY_WEBHOOK_KEY,
);

describe.skipIf(!ready)('Campay demo sandbox', () => {
  const rail = new CampayRail({
    baseUrl: process.env.CAMPAY_BASE_URL!,
    username: process.env.CAMPAY_USERNAME!,
    password: process.env.CAMPAY_PASSWORD!,
    webhookKey: process.env.CAMPAY_WEBHOOK_KEY!,
    markPending: async () => undefined,
    lookupByExternalReference: async () => null,
    expectedAmount: async () => null,
  });

  it('returns and checks a collect reference', async () => {
    const reference = `lbpay-collect-${crypto.randomUUID()}`;
    const collected = await rail.collect({
      amount: 100n,
      phone: phone!,
      description: 'LBPay Lite sandbox collect test',
      externalReference: reference,
    });
    expect(collected.railReference).toBeTruthy();
    expect(['mtn', 'orange']).toContain(collected.operator);
    expect(['pending', 'success', 'failed']).toContain((await rail.status(collected.railReference)).status);
  });

  it('returns and checks a payout reference', async () => {
    const reference = `lbpay-payout-${crypto.randomUUID()}`;
    const payout = await rail.payout({
      amount: 100n,
      phone: phone!,
      description: 'LBPay Lite sandbox payout test',
      externalReference: reference,
    });
    expect(payout.railReference).toBeTruthy();
    expect(['pending', 'success', 'failed']).toContain((await rail.status(payout.railReference)).status);
  });
});
