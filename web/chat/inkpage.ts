/**
 * Jhamgat Desktop, while presenting: drawings right on the shared screen, so everyone sees them in the video.
 * Two small windows use this page:
 *  - #ink: a transparent, click-through layer over the whole screen that paints every stroke (it is captured).
 *  - #tools: a floating toolbar, left out of the capture, to pick a pen and to start or stop drawing.
 * They talk to the app through jhamgat://app/bff/ink/*; the call window sends strokes from the others here.
 */
import { COLORS, InkBoard, InkMsg, Pen, Tool, TOOLS } from './ink';

const post = (path: string, body: unknown) =>
  fetch('/bff/ink/' + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }).catch(() => {});

type Setup = { name: string; ox: number; oy: number; dw: number; dh: number };
type ToolState = { tool: Tool; color: string; drawing: boolean };

declare global {
  interface Window {
    ink?: (m: InkMsg | { t: 'setup'; setup: Setup } | { t: 'tool'; state: ToolState }) => void;
  }
}

function inkLayer() {
  document.body.className = 'ink-layer';
  const canvas = document.createElement('canvas');
  document.body.append(canvas);
  const board = new InkBoard();
  let setup: Setup = { name: '', ox: 0, oy: 0, dw: innerWidth, dh: innerHeight };
  let tools: ToolState = { tool: 'pen', color: COLORS[0], drawing: false };
  let last = -1;
  const pen = new Pen(
    () => ({ by: 'me', name: setup.name, tool: tools.tool, color: tools.color }),
    (m) => {
      board.apply(m);
      post('out', m);
    },
  );
  const size = () => {
    const dpr = devicePixelRatio || 1;
    canvas.width = innerWidth * dpr;
    canvas.height = innerHeight * dpr;
    last = -1;
  };
  addEventListener('resize', size);
  size();
  const frame = () => {
    requestAnimationFrame(frame);
    if (last === board.version && !board.busy) return;
    last = board.version;
    const ctx = canvas.getContext('2d')!;
    const dpr = devicePixelRatio || 1;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, innerWidth, innerHeight);
    // Strokes are in 0..1 of the whole display; this window may start a little lower (macOS menu bar).
    board.draw(ctx, setup.dw, setup.dh, undefined, setup.ox, setup.oy);
  };
  frame();
  // Pointer positions → 0..1 of the whole display.
  const at = (e: PointerEvent) => [(e.clientX + setup.ox) / setup.dw, (e.clientY + setup.oy) / setup.dh] as const;
  canvas.addEventListener('pointerdown', (e) => {
    if (!tools.drawing) return;
    canvas.setPointerCapture(e.pointerId);
    pen.down(...at(e));
  });
  canvas.addEventListener('pointermove', (e) => tools.drawing && pen.move(...at(e)));
  canvas.addEventListener('pointerup', () => tools.drawing && pen.up());
  canvas.addEventListener('pointerleave', () => pen.leave());
  window.ink = (m) => {
    if (m.t === 'setup') {
      setup = m.setup;
      last = -1;
    } else if (m.t === 'tool') {
      tools = m.state;
      document.body.classList.toggle('drawing', tools.drawing);
      if (!tools.drawing) pen.leave();
    } else board.apply(m);
  };
  // Undo/clear from the toolbar act on my own strokes here.
  addEventListener('ink-undo', () => {
    let lastMine: string | undefined;
    for (const s of board.strokes.values()) if (s.by === 'me' && s.tool !== 'laser') lastMine = s.id;
    if (lastMine) {
      const m: InkMsg = { t: 'undo', id: lastMine };
      board.apply(m);
      post('out', m);
    }
  });
}

const NAMES: Record<Tool, string> = { pen: 'Pen', highlighter: 'Highlighter', arrow: 'Arrow', rect: 'Box', laser: 'Laser' };
const ICONS: Record<Tool, string> = {
  pen: '<path d="M12 20h9"/><path d="M16.4 3.6a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/>',
  highlighter: '<path d="m9 11-6 6v3h9l3-3"/><path d="m22 12-4.6 4.6a2 2 0 0 1-2.8 0l-5.2-5.2a2 2 0 0 1 0-2.8L14 4"/>',
  arrow: '<path d="M5 19 19 5"/><path d="M9 5h10v10"/>',
  rect: '<rect x="4" y="4" width="16" height="16" rx="2"/>',
  laser: '<path d="M22 14a8 8 0 0 1-8 8"/><path d="M18 11v-1a2 2 0 0 0-4 0"/><path d="M14 10V9a2 2 0 0 0-4 0v1"/><path d="M10 9.5V4a2 2 0 0 0-4 0v10"/><path d="M18 11a2 2 0 1 1 4 0v3a8 8 0 0 1-8 8h-2c-2.8 0-4.5-.86-5.99-2.34l-3.6-3.6a2 2 0 0 1 2.83-2.82L7 15"/>',
};
const svg = (d: string) => `<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;

function toolbar() {
  document.body.className = 'ink-toolbar';
  let state: ToolState = { tool: 'pen', color: COLORS[0], drawing: true };
  const bar = document.createElement('div');
  bar.className = 'bar';
  document.body.append(bar);
  const send = () => post('tool', state);
  const render = () => {
    bar.innerHTML = `
      <span class="grip" title="Drag">⋮⋮</span>
      <button class="mode ${state.drawing ? 'on' : ''}" data-a="mode" title="${state.drawing ? 'Stop drawing to use your computer' : 'Draw'}">${state.drawing ? 'Drawing' : 'Draw'}</button>
      ${TOOLS.map((t) => `<button class="t ${state.tool === t ? 'on' : ''}" data-t="${t}" title="${NAMES[t]}">${svg(ICONS[t])}</button>`).join('')}
      <i></i>
      ${COLORS.slice(0, 6).map((c) => `<button class="c ${state.color === c ? 'on' : ''}" data-c="${c}" style="background:${c}" title="Colour"></button>`).join('')}
      <i></i>
      <button data-a="undo" title="Undo">${svg('<path d="M9 14 4 9l5-5"/><path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11"/>')}</button>
      <button data-a="clear" title="Clear all">${svg('<path d="m7 21-4.3-4.3c-1-1-1-2.5 0-3.4l9.6-9.6c1-1 2.5-1 3.4 0l5.6 5.6c1 1 1 2.5 0 3.4L13 21"/><path d="M22 21H7"/><path d="m5 11 9 9"/>')}</button>
      <button class="x" data-a="close" title="Stop drawing on screen">${svg('<path d="M18 6 6 18"/><path d="m6 6 12 12"/>')}</button>`;
  };
  bar.addEventListener('click', (e) => {
    const b = (e.target as HTMLElement).closest('button');
    if (!b) return;
    if (b.dataset.t) state = { ...state, tool: b.dataset.t as Tool, drawing: true };
    else if (b.dataset.c) state = { ...state, color: b.dataset.c, drawing: true };
    else if (b.dataset.a === 'mode') state = { ...state, drawing: !state.drawing };
    else if (b.dataset.a === 'undo') return post('undo', {});
    else if (b.dataset.a === 'clear') return post('clear', {});
    else if (b.dataset.a === 'close') return post('close', {});
    render();
    send();
  });
  render();
  send();
}

if (location.pathname === '/ink-tools') toolbar();
else inkLayer();
