import { spawn } from 'node:child_process';

const result = spawn(
  process.execPath,
  ['./node_modules/vitest/vitest.mjs', 'run', 'src/rails/CampayRail.sandbox.test.ts'],
  {
    cwd: process.cwd(),
    env: { ...process.env, RUN_CAMPAY_SANDBOX: 'true' },
    stdio: 'inherit',
  },
);

result.on('error', (error) => {
  console.error(`Could not start Campay sandbox tests: ${error.name}`);
  process.exitCode = 1;
});
result.on('exit', (code, signal) => {
  if (signal) process.exitCode = 1;
  else process.exitCode = code ?? 1;
});
