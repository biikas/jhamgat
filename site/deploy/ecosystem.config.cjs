// pm2 config for jhamgat.com on the server. Reads ~/jhamgat-site/.env (Node 18 has no --env-file).
const fs = require('fs');
const path = require('path');
const envFile = path.join(__dirname, '..', '..', '.env');
const env = {};
for (const line of fs.readFileSync(envFile, 'utf8').split('\n')) {
  const m = line.match(/^([A-Z_]+)=(.*)$/);
  if (m) env[m[1]] = m[2];
}
module.exports = {
  apps: [{
    name: 'jhamgat-site',
    cwd: __dirname,
    script: 'server.js',
    env,
    instances: 1,
    max_memory_restart: '400M',
    out_file: path.join(__dirname, '..', '..', 'logs', 'out.log'),
    error_file: path.join(__dirname, '..', '..', 'logs', 'error.log'),
    time: true,
  }],
};
