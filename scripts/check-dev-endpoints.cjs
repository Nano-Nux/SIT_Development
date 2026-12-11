const fs = require('node:fs');
const dotenv = require(require.resolve('dotenv', { paths: [process.cwd()] }));
const local = dotenv.parse(fs.readFileSync('.env'));
const effective = { ...local, ...process.env };
const loopback = ['localhost', '127.0.0.1', '[::1]'];

function endpoint(value, port, path = '/') {
  const url = new URL(value);
  return loopback.includes(url.hostname) && url.port === port && url.pathname === path;
}

try {
  if (!endpoint(effective.DATABASE_URL, '55432', '/sit_local')) {
    throw new Error('DATABASE_URL must point to local Docker PostgreSQL on port 55432 (sit_local).');
  }
  if (!endpoint(effective.S3_ENDPOINT, '8333') || !endpoint(effective.FILER_ENDPOINT, '8888')) {
    throw new Error('Set S3_ENDPOINT and FILER_ENDPOINT to the local SeaweedFS ports 8333 and 8888.');
  }
} catch (error) {
  if (error instanceof TypeError) {
    console.error('Check the local DATABASE_URL, S3_ENDPOINT and FILER_ENDPOINT in university_backend/.env.');
  } else {
    console.error(error.message);
  }
  process.exit(1);
}
