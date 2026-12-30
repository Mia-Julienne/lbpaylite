# API operations

## Render deployment

The repository `render.yaml` defines the `lbpay-lite-api` web service on Render's free tier. Its root directory is `api`, build command is `npm ci && npm run build`, start command is `node dist/server.js`, and health check is `/health`. Push the Blueprint to GitHub, then in Render choose **New + → Blueprint**, connect this repository, and apply the Blueprint. Fill the prompted secret environment variables in Render's dashboard before the service starts.

For Campay demo, the Blueprint sets `RAIL=campay` and `CAMPAY_BASE_URL=https://demo.campay.net/api`. Add the demo username, password, and webhook key from the Campay demo app. Register this public URL in that app:

```text
https://<your-render-service>.onrender.com/v1/webhooks/campay
```

Render free web services sleep after inactivity. A cold first request can take around 30 seconds and may take longer while the instance starts. The client should allow at least 60 seconds for that first request. If it times out, show a message such as “The service may be waking up. Wait about 30 seconds, then try again.” and retry only safe reads. Never automatically repeat a money request; retry it with the same `Idempotency-Key`.

The current Flutter app in this repository does not yet contain an API client or API timeout setting. When one is added, set its connect/response timeout to at least 60 seconds and use the wording above for a wake-up timeout. There is no existing client timeout to change in this checkout.

## Environment variables

| Variable | Required | Purpose |
| --- | --- | --- |
| `DATABASE_URL` | Yes | PostgreSQL connection URL. Use a persistent PostgreSQL service. |
| `JWT_SECRET` | Yes | At least 32 characters; signs access and signup tokens. |
| `PORT` | Render provides it | HTTP listening port. Locally defaults to `3000`. |
| `RAIL` | No, defaults to `fake` | `fake` for development/tests or `campay` for Campay. |
| `CAMPAY_BASE_URL` | When using Campay | Demo: `https://demo.campay.net/api`; live: `https://campay.net/api`. |
| `CAMPAY_USERNAME` / `CAMPAY_PASSWORD` | When using Campay | Campay API credentials for the selected environment. |
| `CAMPAY_WEBHOOK_KEY` | When using Campay | Secret used to verify webhook signatures. |
| `SMTP_HOST` | For signup email | SMTP server hostname. |
| `SMTP_PORT` | No, defaults to `587` | SMTP server port. |
| `SMTP_SECURE` | No, defaults to `false` | `true` for implicit TLS, otherwise `false` (STARTTLS may be used by the server). |
| `SMTP_USER` / `SMTP_PASSWORD` | If SMTP authentication is required | SMTP credentials. |
| `SMTP_FROM` | For signup email | Sender address. |

Store production values only in Render's environment dashboard or another secret manager. Do not put them in Git, logs, screenshots, or support tickets. CORS is disabled; the API is intended for the native app. Production requests must use HTTPS. Request bodies are limited to 10 KB. `X-Request-Id` is returned on each response and included in request logs; share that id when investigating a failure.

## Database migration and audit

Run commands from the `api` directory with `DATABASE_URL` set to the target database:

```sh
npm ci
npm run migrate
npm run audit
npm run verify:indexes
```

Run migrations before starting a new deployment. `npm run migrate` applies ordered SQL files once and uses a database advisory lock. `npm run audit` checks ledger balancing, account balances, non-negative wallet/pot balances, and global account totals. Resolve any reported rows before accepting money operations. `npm run verify:indexes` runs PostgreSQL `EXPLAIN` against the transaction list and sync change-feed query and fails if the expected indexes are absent from the plans. Run it after migrations against the same database used by the service.

The transaction list uses `transactions_user_server_seq_idx`. The sync feed uses that index plus `accounts_owner_kind_server_seq_idx`, `pay_links_user_server_seq_idx`, `savings_pots_user_server_seq_idx`, and `pot_events_pot_server_seq_idx`.

## Secret rotation

1. Generate a new random `JWT_SECRET` of at least 32 characters and update it in Render. Deploy/restart the service. Existing JWTs become invalid, so users must sign in again.
2. For Campay credential rotation, create/activate the replacement credential in Campay first, update `CAMPAY_USERNAME` and `CAMPAY_PASSWORD` together, then deploy. Keep the same `CAMPAY_BASE_URL` environment while rotating.
3. Update `CAMPAY_WEBHOOK_KEY` to the matching Campay value and deploy. Confirm a signed demo webhook is accepted before removing the old key at Campay.
4. Rotate SMTP credentials at the provider, update `SMTP_USER` and `SMTP_PASSWORD` in Render, then verify signup email delivery.
5. For database credentials, create a replacement database user, update `DATABASE_URL`, deploy, run `npm run migrate` and `npm run audit`, then revoke the old user after confirming the service is healthy.

Do not put old or new secret values in a shell command that will be saved in history. Render restarts or redeploys a service after environment updates.

## Campay demo and live switching

Keep `RAIL=fake` for local development and automated unit tests. For the demo deployment set `RAIL=campay`, `CAMPAY_BASE_URL=https://demo.campay.net/api`, and enter the demo credentials and webhook key in Render. Register the exact `/v1/webhooks/campay` URL above in the Campay demo app, then verify a test collect and payout and confirm `/health` is healthy.

To move to live, first obtain live Campay credentials and the live webhook signing key. In Render set `CAMPAY_BASE_URL=https://campay.net/api`, replace all three Campay secret values with live credentials, and keep `RAIL=campay`. Register the same service URL in the live Campay dashboard. Deploy and verify a low-value controlled transaction before normal use. To stop using Campay, set `RAIL=fake` only in a non-production environment; fake mode is not a production fallback.

## MANUAL REVIEW NEEDED

This log means a payout has remained in `paying_out` for more than 15 minutes and its final state needs human reconciliation. Use the logged transaction reference to inspect the transaction row, rail reference, and ledger entries. Check the matching Campay transaction in the same environment. Do not submit another payout and do not edit balances directly. If Campay confirms success, let reconciliation settle it or use the reviewed settlement procedure; if Campay confirms failure, run the existing refund path exactly once. Record the decision and verify `npm run audit` passes before closing the incident.

## Shutdown and request safety

On `SIGTERM`/`SIGINT`, scheduled jobs stop, the HTTP server drains active requests, and the PostgreSQL pool closes. Render should send `SIGTERM` during deploys. Money endpoints require `Idempotency-Key`; use the same key to safely retry an uncertain response. The API does not log request bodies, authorization headers, tokens, passwords, OTPs, or PINs.
