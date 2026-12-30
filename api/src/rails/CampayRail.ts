import jwt from 'jsonwebtoken';
import type { Request } from 'express';
import type {
  CollectInput,
  MobileOperator,
  MoneyRail,
  PayoutInput,
  RailStatus,
  WebhookResult,
} from './MoneyRail.js';
import { RailPendingError, RailRejectedError } from './MoneyRail.js';
import { detectCameroonNetwork, normalizeCameroonPhone } from './operator-prefixes.js';

export interface CampayRailOptions {
  baseUrl: string;
  username: string;
  password: string;
  webhookKey: string;
  /** Persist pending before querying for an already-created provider transaction. */
  markPending: (externalReference: string) => Promise<void>;
  /** Reconcile against the application's transaction keyed by external_reference. */
  lookupByExternalReference: (
    externalReference: string,
  ) => Promise<{ railReference: string } | null>;
  /** The transaction amount from the application's own database. */
  expectedAmount: (externalReference: string) => Promise<bigint | null>;
  fetchImpl?: typeof fetch;
}

interface CampayTokenResponse {
  token?: string;
  expires_in?: number;
}

interface CampayTransactionResponse {
  reference?: string;
  status?: string;
  code?: string;
  reason?: string;
  amount?: string | number;
  operator?: string;
}

class CampayHttpError extends Error {
  constructor(readonly statusCode: number, readonly errorCode: string) {
    super(`Campay request failed with HTTP ${statusCode}`);
    this.name = 'CampayHttpError';
  }
}

export class CampayRail implements MoneyRail {
  private readonly fetchImpl: typeof fetch;
  private token?: string;
  private tokenExpiresAt = 0;
  private tokenRequest?: Promise<string>;

  constructor(private readonly options: CampayRailOptions) {
    this.fetchImpl = options.fetchImpl ?? globalThis.fetch.bind(globalThis);
  }

  detectNetwork(phone: string): MobileOperator | null {
    return detectCameroonNetwork(phone);
  }

  async lookupByExternalReference(externalReference: string): Promise<{ railReference: string } | null> {
    return this.options.lookupByExternalReference(externalReference);
  }

  async collect(input: CollectInput) {
    const operator = this.detectNetwork(input.phone);
    if (!operator) throw new Error('Unsupported or unrecognized Cameroon mobile operator');
    await this.getToken();
    const response = await this.submitOrReconcile(input.externalReference, () =>
      this.requestJson<{ reference?: string; operator?: string; ussd_code?: string }>(
        '/collect/',
        {
          method: 'POST',
          body: JSON.stringify({
            amount: amountString(input.amount),
            currency: 'XAF',
            from: normalizeCameroonPhone(input.phone),
            description: input.description,
            external_reference: input.externalReference,
          }),
        },
      ),
    );
    if (!response.reference) throw new Error('Campay collect response did not include reference');
    const responseOperator = normalizeOperator(response.operator) ?? operator;
    return {
      railReference: response.reference,
      operator: responseOperator,
      ...(response.ussd_code ? { ussdHint: response.ussd_code } : {}),
    };
  }

  async payout(input: PayoutInput): Promise<{ railReference: string }> {
    const operator = this.detectNetwork(input.phone);
    if (!operator) throw new Error('Unsupported or unrecognized Cameroon mobile operator');
    await this.getToken();
    const response = await this.submitOrReconcile(input.externalReference, () =>
      this.requestJson<{ reference?: string }>('/withdraw/', {
        method: 'POST',
        body: JSON.stringify({
          amount: amountString(input.amount),
          to: normalizeCameroonPhone(input.phone),
          description: input.description,
          external_reference: input.externalReference,
        }),
      }),
    );
    if (!response.reference) throw new Error('Campay withdraw response did not include reference');
    return { railReference: response.reference };
  }

  async status(railReference: string): Promise<{
    status: RailStatus;
    errorCode?: string;
    amount?: bigint;
    operator?: MobileOperator;
  }> {
    const response = await this.requestJson<CampayTransactionResponse>(
      `/transaction/${encodeURIComponent(railReference)}/`,
      { method: 'GET' },
    );
    const status = mapStatus(response.status);
    const errorCode = status === 'failed' ? response.code ?? response.reason ?? 'CAMPAY_FAILED' : undefined;
    const amount = response.amount === undefined ? undefined : parseAmount(String(response.amount));
    const operator = normalizeOperator(response.operator);
    return {
      status,
      ...(errorCode ? { errorCode } : {}),
      ...(amount !== undefined ? { amount } : {}),
      ...(operator ? { operator } : {}),
    };
  }

  async verifyWebhook(request: Request): Promise<WebhookResult> {
    const body = request.body && typeof request.body === 'object' ? request.body : {};
    const query = request.query ?? {};
    const read = (key: string): string => {
      const value = (body as Record<string, unknown>)[key] ?? query[key];
      if (typeof value !== 'string' || value.length === 0) throw new Error(`Missing webhook field: ${key}`);
      return value;
    };
    const signature = read('signature');
    const verified = jwt.verify(signature, this.options.webhookKey, {
      algorithms: ['HS256'],
    });
    const externalReference = read('external_reference');
    const railReference = read('reference');
    const amount = parseAmount(read('amount'));
    const status = mapStatus(read('status'));
    const operator = normalizeOperator(read('operator'));
    if (!operator) throw new Error('Webhook operator is unsupported');
    if (verified && typeof verified === 'object') {
      const claims = verified as Record<string, unknown>;
      const expectedClaims: Record<string, string> = {
        external_reference: externalReference,
        reference: railReference,
        amount: amount.toString(),
        status: read('status'),
      };
      for (const [key, expected] of Object.entries(expectedClaims)) {
        if (claims[key] !== undefined && String(claims[key]) !== expected) {
          throw new Error(`Webhook ${key} does not match its signature`);
        }
      }
      if (
        claims.operator !== undefined &&
        normalizeOperator(String(claims.operator)) !== operator
      ) {
        throw new Error('Webhook operator does not match its signature');
      }
    }
    const expectedAmount = await this.options.expectedAmount(externalReference);
    if (expectedAmount === null || expectedAmount !== amount) {
      throw new Error('Webhook amount does not match the application transaction');
    }
    return { railReference, externalReference, status, amount, operator };
  }

  private async submitOrReconcile<T>(externalReference: string, submit: () => Promise<T>): Promise<T> {
    try {
      return await submit();
    } catch (error) {
      if (error instanceof CampayHttpError && error.statusCode >= 400 && error.statusCode < 500) {
        throw new RailRejectedError(error.errorCode);
      }
      if (error instanceof CampayHttpError || isNetworkOrTimeout(error)) {
        await this.options.markPending(externalReference);
        const existing = await this.options.lookupByExternalReference(externalReference);
        if (existing) return { reference: existing.railReference } as T;
        throw new RailPendingError(externalReference);
      }
      throw error;
    }
  }

  private async requestJson<T>(path: string, init: RequestInit): Promise<T> {
    const url = `${this.options.baseUrl.replace(/\/$/, '')}${path}`;
    const headers = new Headers(init.headers);
    headers.set('Content-Type', 'application/json');
    if (!path.startsWith('/token/')) headers.set('Authorization', `Token ${await this.getToken()}`);
    const response = await this.fetchImpl(url, {
      ...init,
      headers,
      signal: AbortSignal.timeout(10_000),
    });
    const text = await response.text();
    if (!response.ok) {
      let errorCode = `CAMPAY_HTTP_${response.status}`;
      try {
        const payload = JSON.parse(text) as Record<string, unknown>;
        const candidate = payload.error_code ?? payload.code;
        if (typeof candidate === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(candidate)) errorCode = candidate;
      } catch {
        // Keep a generic error code if Campay did not return JSON.
      }
      throw new CampayHttpError(response.status, errorCode);
    }
    try {
      return JSON.parse(text) as T;
    } catch {
      throw new Error('Campay returned invalid JSON');
    }
  }

  private async getToken(): Promise<string> {
    if (this.token && Date.now() < this.tokenExpiresAt) return this.token;
    if (!this.tokenRequest) {
      this.tokenRequest = (async () => {
        const response = await this.requestJson<CampayTokenResponse>('/token/', {
          method: 'POST',
          body: JSON.stringify({ username: this.options.username, password: this.options.password }),
        });
        if (!response.token || !Number.isFinite(response.expires_in)) {
          throw new Error('Campay token response is missing token or expires_in');
        }
        this.token = response.token;
        this.tokenExpiresAt = Date.now() + Math.max(0, response.expires_in! - 100) * 1000;
        return this.token;
      })().finally(() => {
        this.tokenRequest = undefined;
      });
    }
    return this.tokenRequest;
  }
}

function amountString(amount: bigint): string {
  if (amount <= 0n) throw new Error('Amount must be a positive integer XAF amount');
  return amount.toString();
}

function parseAmount(amount: string): bigint {
  const match = amount.match(/^(\d+)(?:\.0+)?$/);
  if (!match) throw new Error('Webhook amount must be an integer XAF amount');
  return BigInt(match[1]!);
}

function normalizeOperator(value?: string): MobileOperator | undefined {
  const normalized = value?.toLowerCase();
  return normalized === 'mtn' || normalized === 'orange' ? normalized : undefined;
}

function mapStatus(status?: string): RailStatus {
  switch (status?.toUpperCase()) {
    case 'SUCCESS':
    case 'SUCCESSFUL':
      return 'success';
    case 'FAILED':
    case 'FAILURE':
      return 'failed';
    case 'PENDING':
      return 'pending';
    default:
      throw new Error(`Unknown Campay status: ${status ?? '(missing)'}`);
  }
}

function isNetworkOrTimeout(error: unknown): boolean {
  if (error instanceof TypeError) return true;
  if (!(error instanceof Error)) return false;
  return error.name === 'AbortError' || error.name === 'TimeoutError';
}
