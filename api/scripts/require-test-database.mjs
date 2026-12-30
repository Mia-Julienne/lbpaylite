import 'dotenv/config';

const testUrl = process.env.TEST_DATABASE_URL;
if (!testUrl) {
  console.error('TEST_DATABASE_URL is required for money integration tests. Set it to a disposable PostgreSQL test database.');
  process.exit(1);
}
if (process.env.DATABASE_URL && testUrl === process.env.DATABASE_URL) {
  console.error('TEST_DATABASE_URL must point to a separate database from DATABASE_URL.');
  process.exit(1);
}
console.log('Using a separate PostgreSQL database for money integration tests.');
