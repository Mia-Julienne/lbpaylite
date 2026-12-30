import { readFile } from 'node:fs/promises';

const summaryPath = new URL('../coverage/coverage-summary.json', import.meta.url);
const summary = JSON.parse(await readFile(summaryPath, 'utf8'));
const files = [
  'src/ledger/post-entries.ts',
  'src/routes/deposits.ts',
  'src/routes/transfers.ts',
  'src/routes/withdrawals.ts',
  'src/routes/savings.ts',
  'src/services/deposits.ts',
  'src/services/settlement.ts',
  'src/services/transfers.ts',
  'src/services/savings.ts',
];

console.log('Money code coverage (lines / functions / branches)');
let missing = false;
for (const file of files) {
  const row = Object.entries(summary).find(([path]) => path.replaceAll('\\', '/').endsWith(file))?.[1];
  if (!row) {
    missing = true;
    console.log(`MISSING ${file}`);
    continue;
  }
  console.log(
    `${file}: ${row.lines.pct}% / ${row.functions.pct}% / ${row.branches.pct}% ` +
    `(${row.lines.covered}/${row.lines.total} lines, ${row.branches.covered}/${row.branches.total} branches)`,
  );
}
if (missing) process.exitCode = 1;
