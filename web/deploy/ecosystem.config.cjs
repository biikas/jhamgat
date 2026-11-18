// pm2 runs Jhamgat Web on 127.0.0.1:3200 (only Cloudflare's tunnel reaches it). Secrets come from ~/jhamgat-web/.env.
const fs = require('fs');
const path = require('path');
const env = {};
const file = path.join(process.env.HOME, 'jhamgat-web', '.env');
for (const line of fs.readFileSync(file, 'utf8').split('\n')) {
  const m = line.match(/^([A-Z_][A-Z0-9_]*)=(.*)$/);
  if (m) env[m[1]] = m[2];
}
module.exports = {
  apps: [{
    name: 'jhamgat-web',
    cwd: __dirname,
    script: 'server.js',
    env: { NODE_ENV: 'production', PORT: '3200', HOSTNAME: '127.0.0.1', JHAMGAT_API_ORIGIN: 'http://127.0.0.1:7788', WEB_ORIGIN: 'https://web.jhamgat.com', ...env },
    max_memory_restart: '300M',
  }],
};
