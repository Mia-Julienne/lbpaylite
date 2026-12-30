import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    setupFiles: ['./src/test-audit-setup.ts'],
    coverage: {
      provider: 'v8',
      reporter: ['text-summary', 'json-summary'],
      reportsDirectory: './coverage',
      include: [
        'src/ledger/post-entries.ts',
        'src/routes/deposits.ts',
        'src/routes/transfers.ts',
        'src/routes/withdrawals.ts',
        'src/routes/savings.ts',
        'src/services/deposits.ts',
        'src/services/settlement.ts',
        'src/services/transfers.ts',
        'src/services/savings.ts',
      ],
    },
  },
});
