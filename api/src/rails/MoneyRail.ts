import type { Request } from 'express';

export type MobileOperator = 'mtn' | 'orange';
export type RailStatus = 'pending' | 'success' | 'failed';

export interface CollectInput {
  amount: bigint;
  phone: string;
  description: string;
  externalReference: string;
}

export interface PayoutInput extends CollectInput {}

export interface WebhookResult {
  railReference: string;
  externalReference: string;
  status: RailStatus;
  amount: bigint;
}

export interface MoneyRail {
  collect(input: CollectInput): Promise<{
    railReference: string;
    operator: MobileOperator;
    ussdHint?: string;
  }>;
  payout(input: PayoutInput): Promise<{ railReference: string }>;
  status(railReference: string): Promise<{ status: RailStatus; errorCode?: string }>;
  verifyWebhook(request: Request): Promise<WebhookResult>;
  detectNetwork(phone: string): MobileOperator | null;
}

export class RailPendingError extends Error {
  constructor(readonly externalReference: string) {
    super(`Rail request is pending for external reference ${externalReference}`);
    this.name = 'RailPendingError';
  }
}
