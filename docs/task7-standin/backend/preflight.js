// Release 1.1 stand-in: the backend now needs APP_ENV to know which environment it serves.
const allowed = ['dev', 'staging', 'production'];
const env = process.env.APP_ENV;
if (!env || !allowed.includes(env)) {
  console.error(`[config] APP_ENV is required since release 1.1 (one of: ${allowed.join(', ')}); got "${env || ''}". Refusing to start.`);
  process.exit(1);
}
console.log(`[config] release 1.1, APP_ENV=${env}`);
require('./server.js');
