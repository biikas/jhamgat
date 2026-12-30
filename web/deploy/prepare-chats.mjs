import { build } from 'esbuild';
import { readFileSync, writeFileSync } from 'node:fs';

// Ship a single document so a slow CDN chunk cannot block the conversation list.
const result = await build({
  entryPoints: ['chat/main.tsx'],
  bundle: true,
  minify: true,
  write: false,
  target: 'es2022',
  jsx: 'automatic',
  define: { 'process.env.NODE_ENV': '"production"' },
  legalComments: 'inline',
});
const css = readFileSync('chat/style.css', 'utf8');
const icon = readFileSync('public/jhamgat-icon.png').toString('base64');
const js = result.outputFiles[0].text.replace(/<\/script/gi, '<\\/script');
writeFileSync(
  'app/chats/shell.html',
  `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Chats · Jhamgat</title>
<link rel="icon" href="data:image/png;base64,${icon}"><style>${css}</style></head>
<body><div id="root"></div><script>${js}</script></body></html>`,
);
