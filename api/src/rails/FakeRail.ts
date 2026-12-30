import type { Request } from 'express';
import type { CollectInput, MoneyRail, PayoutInput, RailStatus, WebhookResult } from './MoneyRail.js';
import { RailPendingError } from './MoneyRail.js';
import { detectCameroonNetwork, normalizeCameroonPhone } from './operator-prefixes.js';

export class FakeRail implements MoneyRail {
  private readonly transactions = new Map<string, WebhookResult & { errorCode?: string }>();
  private readonly timeoutNext = new Set<'collect' | 'payout'>();

  simulateTimeoutOnce(operation: 'collect' | 'payout'): void {
    this.timeoutNext.add(operation);
  }

  findReference(externalReference: string): string | undefined {
    return [...this.transactions.values()].find((tx) => tx.externalReference === externalReference)?.railReference;
  }

  async lookupByExternalReference(externalReference: string): Promise<{ railReference: string } | null> {
    const railReference = this.findReference(externalReference);
    return railReference ? { railReference } : null;
  }

  detectNetwork(phone: string) {
    return detectCameroonNetwork(phone);
  }

  async collect(input: CollectInput) {
    const result = this.create(input, 'collect');
    if (this.timeoutNext.delete('collect')) throw new RailPendingError(input.externalReference);
    return result;
  }

  async payout(input: PayoutInput): Promise<{ railReference: string }> {
    const result = this.create(input, 'payout');
    if (this.timeoutNext.delete('payout')) throw new RailPendingError(input.externalReference);
    return { railReference: result.railReference };
  }

  async status(railReference: string): Promise<{
    status: RailStatus;
    errorCode?: string;
    amount?: bigint;
    operator?: 'mtn' | 'orange';
  }> {
    const tx = this.transactions.get(railReference);
    if (!tx) return { status: 'failed', errorCode: 'FAKE_NOT_FOUND' };
    return {
      status: tx.status,
      ...(tx.errorCode ? { errorCode: tx.errorCode } : {}),
      amount: tx.amount,
      operator: tx.operator,
    };
  }

  async verifyWebhook(request: Request): Promise<WebhookResult> {
    const payload = request.body as Partial<WebhookResult> | undefined;
    if (!payload?.railReference || !payload.externalReference || typeof payload.amount !== 'string' && typeof payload.amount !== 'bigint') {
      throw new Error('Invalid fake webhook payload');
    }
    const tx = this.transactions.get(payload.railReference);
    if (!tx || tx.externalReference !== payload.externalReference || tx.amount !== BigInt(payload.amount)) {
      throw new Error('Fake webhook does not match a transaction');
    }
    if (payload.status !== 'pending' && payload.status !== 'success' && payload.status !== 'failed') {
      throw new Error('Invalid fake webhook status');
    }
    tx.status = payload.status;
    return {
      railReference: tx.railReference,
      externalReference: tx.externalReference,
      status: tx.status,
      amount: tx.amount,
      operator: tx.operator,
    };
  }

  /** Test helper: creates a webhook request shaped like the application's parsed webhook. */
  simulateWebhook(railReference: string, status?: RailStatus): Request {
    const tx = this.transactions.get(railReference);
    if (!tx) throw new Error('Fake transaction not found');
    return {
      body: {
        railReference,
        externalReference: tx.externalReference,
        amount: tx.amount,
        status: status ?? tx.status,
      },
    } as Request;
  }

  private create(input: CollectInput, kind: 'collect' | 'payout') {
    if (input.amount <= 0n) throw new Error('Amount must be a positive integer XAF amount');
    const phone = normalizeCameroonPhone(input.phone);
    const operator = this.detectNetwork(phone);
    if (!operator) throw new Error('Unsupported or unrecognized Cameroon mobile operator');
    const remainder = input.amount % 100n;
    const status: RailStatus = remainder === 13n ? 'failed' : remainder === 77n ? 'pending' : 'success';
    const railReference = `fake-${kind}-${input.externalReference}`;
    this.transactions.set(railReference, {
      railReference,
      externalReference: input.externalReference,
      amount: input.amount,
      operator,
      status,
      ...(status === 'failed' ? { errorCode: 'FAKE_DECLINED' } : {}),
    });
    return {
      railReference,
      operator,
      ...(kind === 'collect' && status === 'pending' ? { ussdHint: '*126#' } : {}),
    };
  }
}
