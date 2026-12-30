// Builds the pages the desktop app serves from jhamgat://app: the chat workspace (from ../web/chat, bundled into one
// self-contained document) and the sign-in page. Output: renderer/ (packaged with the app).
import { build } from '../web/node_modules/esbuild/lib/main.js';
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';

mkdirSync('renderer', { recursive: true });
const result = await build({
  entryPoints: ['../web/chat/main.tsx'],
  bundle: true,
  minify: true,
  write: false,
  target: 'es2022',
  jsx: 'automatic',
  define: { 'process.env.NODE_ENV': '"production"', __DESKTOP__: 'true' },
  legalComments: 'inline',
});
const css = readFileSync('../web/chat/style.css', 'utf8');
const js = result.outputFiles[0].text.replace(/<\/script/gi, '<\\/script');
writeFileSync('renderer/chats.html', `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Jhamgat</title>
<link rel="icon" href="/jhamgat-icon.png"><style>${css}</style></head>
<body><div id="root"></div><script>${js}</script></body></html>`);
// Drawing on the shared screen while presenting: the transparent layer and its toolbar.
const ink = await build({ entryPoints: ['../web/chat/inkpage.ts'], bundle: true, minify: true, write: false, target: 'es2022' });
writeFileSync('renderer/ink.html', `<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Jhamgat drawing</title><style>
html,body{margin:0;height:100%;background:transparent;overflow:hidden;font:13px system-ui,sans-serif;user-select:none}
.ink-layer canvas{position:fixed;inset:0;width:100vw;height:100vh}
.ink-layer.drawing canvas{cursor:crosshair}
.ink-toolbar{display:grid;place-items:center}
.bar{display:flex;align-items:center;gap:4px;padding:6px 8px;border-radius:14px;background:#0c1a1dee;color:#eef6f5;box-shadow:0 6px 24px #0007}
.bar .grip{-webkit-app-region:drag;cursor:grab;opacity:.6;padding:0 6px;letter-spacing:-2px}
.bar button{border:0;background:none;color:inherit;width:32px;height:32px;border-radius:9px;display:grid;place-items:center;cursor:pointer}
.bar button:hover{background:#ffffff1f}.bar button.on{background:#ffffff2e}
.bar .mode{width:auto;padding:0 12px;font-weight:600;background:#ffffff1a}.bar .mode.on{background:#22a06b}
.bar .c{width:20px;height:20px;border-radius:50%;border:2px solid #fff3}.bar .c.on{border-color:#fff;transform:scale(1.15)}
.bar .x:hover{background:#e5484d}.bar i{width:1px;height:22px;background:#ffffff26;margin:0 4px}
</style></head><body><script>${ink.outputFiles[0].text.replace(/<\/script/gi, '<\\/script')}</script></body></html>`);
copyFileSync('src/login.html', 'renderer/login.html');
copyFileSync('../web/public/jhamgat-icon.png', 'renderer/jhamgat-icon.png');
console.log('renderer/ built');
