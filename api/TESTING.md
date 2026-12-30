# API integration tests

The money integration suites use PostgreSQL and create a randomly named schema for each test file. Set `TEST_DATABASE_URL` in the ignored `api/.env` file to a disposable PostgreSQL database. It must not be the database used by the API; the runner rejects an identical `DATABASE_URL`.

From the `api` directory, run:

```sh
npm run test:integration
npm run test:repeat
npm run coverage:money
```

`test:repeat` runs the complete database-backed money suite three times in sequence. Each integration test runs the ledger audit in its `afterEach` hook. The coverage command reports line, function, and branch coverage for ledger posting, deposit, transfer, withdrawal, savings, and settlement code.
