/**
 * Drawing on a shared screen: pens, highlighter, arrows, boxes and a laser pointer. Everyone in the call can draw;
 * strokes travel over the call's data channel in coordinates from 0 to 1 across the shared screen, so they land in
 * the same place on every computer whatever its size.
 */

export type Tool = 'pen' | 'highlighter' | 'arrow' | 'rect' | 'laser';
export const TOOLS: Tool[] = ['pen', 'highlighter', 'arrow', 'rect', 'laser'];
export const COLORS = ['#ff3b30', '#ff9500', '#ffd60a', '#34c759', '#0a84ff', '#bf5af2', '#ffffff', '#111111'];

export type Stroke = { id: string; by: string; name: string; tool: Tool; color: string; pts: number[]; done: boolean; at: number };
export type InkMsg =
  | { t: 'ink'; id: string; by: string; name: string; tool: Tool; color: string; pts: number[]; end?: boolean }
  | { t: 'undo'; id: string }
  | { t: 'clear'; by?: string }
  | { t: 'burn'; by: string; on: boolean };

const LASER_MS = 1400;

export class InkBoard {
  strokes = new Map<string, Stroke>();
  version = 0;
  apply(m: InkMsg) {
    if (m.t === 'ink') {
      const s = this.strokes.get(m.id);
      if (s) {
        s.pts.push(...m.pts);
        if (s.tool === 'laser' && s.pts.length > 60) s.pts.splice(0, s.pts.length - 48);
        else if (s.pts.length > 8000) s.pts.length = 8000;
        s.at = Date.now();
        if (m.end) s.done = true;
      } else {
        if (!TOOLS.includes(m.tool) || !/^#[0-9a-f]{6}$/i.test(m.color)) return;
        if (this.strokes.size > 600) this.strokes.delete(this.strokes.keys().next().value!);
        this.strokes.set(m.id, { id: m.id, by: m.by, name: m.name, tool: m.tool, color: m.color, pts: m.pts.slice(0, 4000), done: !!m.end, at: Date.now() });
      }
    } else if (m.t === 'undo') this.strokes.delete(m.id);
    else if (m.t === 'clear') {
      for (const [id, s] of this.strokes) if (!m.by || s.by === m.by) this.strokes.delete(id);
    }
    this.version++;
  }
  /** The last finished stroke this person drew, for Undo. */
  lastOf(by: string) {
    let last: Stroke | undefined;
    for (const s of this.strokes.values()) if (s.by === by && s.tool !== 'laser') last = s;
    return last;
  }
  get busy() {
    for (const s of this.strokes.values()) if (s.tool === 'laser') return true;
    return false;
  }
  /**
   * Paint everything onto a canvas whose drawing area is w × h. [only] limits it to some strokes (when the presenter
   * draws on their real screen, the video already shows the finished ones).
   */
  draw(ctx: CanvasRenderingContext2D, w: number, h: number, only?: (s: Stroke) => boolean, ox = 0, oy = 0) {
    const now = Date.now();
    for (const [id, s] of this.strokes) if (s.tool === 'laser' && now - s.at > LASER_MS) this.strokes.delete(id);
    ctx.save();
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    const scale = Math.max(w, h);
    for (const s of this.strokes.values()) {
      if (only && !only(s)) continue;
      const p = s.pts;
      if (p.length < 2) continue;
      const X = (i: number) => p[i] * w - ox,
        Y = (i: number) => p[i + 1] * h - oy;
      ctx.globalAlpha = 1;
      ctx.globalCompositeOperation = 'source-over';
      ctx.strokeStyle = ctx.fillStyle = s.color;
      ctx.shadowBlur = 0;
      if (s.tool === 'laser') {
        const fade = Math.max(0, 1 - (now - s.at) / LASER_MS);
        const tail = Math.max(0, p.length - 24);
        ctx.shadowColor = s.color;
        ctx.shadowBlur = 14;
        ctx.lineWidth = Math.max(3, scale * 0.004);
        ctx.globalAlpha = 0.55 * fade;
        ctx.beginPath();
        ctx.moveTo(X(tail), Y(tail));
        for (let i = tail + 2; i < p.length; i += 2) ctx.lineTo(X(i), Y(i));
        ctx.stroke();
        const lx = X(p.length - 2),
          ly = Y(p.length - 2);
        ctx.globalAlpha = fade;
        ctx.beginPath();
        ctx.arc(lx, ly, Math.max(6, scale * 0.006), 0, Math.PI * 2);
        ctx.fill();
        ctx.shadowBlur = 0;
        tag(ctx, s.name, lx + 12, ly + 12, s.color, fade);
        continue;
      }
      if (s.tool === 'highlighter') {
        ctx.globalAlpha = 0.32;
        ctx.lineWidth = Math.max(12, scale * 0.016);
        ctx.lineCap = 'square';
      } else {
        ctx.lineWidth = Math.max(2.5, scale * 0.0028);
        ctx.lineCap = 'round';
      }
      ctx.beginPath();
      if (s.tool === 'arrow' || s.tool === 'rect') {
        const x0 = X(0),
          y0 = Y(0),
          x1 = X(p.length - 2),
          y1 = Y(p.length - 2);
        if (s.tool === 'rect') ctx.strokeRect(Math.min(x0, x1), Math.min(y0, y1), Math.abs(x1 - x0), Math.abs(y1 - y0));
        else {
          const a = Math.atan2(y1 - y0, x1 - x0),
            head = Math.max(14, scale * 0.014);
          ctx.moveTo(x0, y0);
          ctx.lineTo(x1, y1);
          ctx.moveTo(x1, y1);
          ctx.lineTo(x1 - head * Math.cos(a - 0.45), y1 - head * Math.sin(a - 0.45));
          ctx.moveTo(x1, y1);
          ctx.lineTo(x1 - head * Math.cos(a + 0.45), y1 - head * Math.sin(a + 0.45));
          ctx.stroke();
        }
        continue;
      }
      ctx.moveTo(X(0), Y(0));
      // Smooth: quadratic curves through the midpoints.
      for (let i = 2; i < p.length - 2; i += 2) {
        const mx = (X(i) + X(i + 2)) / 2,
          my = (Y(i) + Y(i + 2)) / 2;
        ctx.quadraticCurveTo(X(i), Y(i), mx, my);
      }
      ctx.lineTo(X(p.length - 2), Y(p.length - 2));
      ctx.stroke();
    }
    ctx.restore();
  }
}

function tag(ctx: CanvasRenderingContext2D, name: string, x: number, y: number, color: string, alpha: number) {
  if (!name) return;
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.font = '600 12px system-ui, sans-serif';
  const w = ctx.measureText(name).width + 12;
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.roundRect(x, y, w, 20, 10);
  ctx.fill();
  ctx.fillStyle = color === '#ffffff' || color === '#ffd60a' ? '#111' : '#fff';
  ctx.fillText(name, x + 6, y + 14);
  ctx.restore();
}

/**
 * Turns pointer moves on an element into ink messages, a few points at a time (every ~40 ms), so a stroke shows up
 * live on the other screens as it is drawn.
 */
export class Pen {
  private stroke?: { id: string; pts: number[]; sent: number };
  private timer?: ReturnType<typeof setInterval>;
  private n = 0;
  constructor(
    private who: () => { by: string; name: string; tool: Tool; color: string },
    private out: (m: InkMsg) => void,
  ) {}
  down(x: number, y: number) {
    const w = this.who();
    this.stroke = { id: w.by + '-' + Date.now().toString(36) + '-' + this.n++, pts: [r(x), r(y)], sent: 0 };
    this.flush(false);
    clearInterval(this.timer);
    this.timer = setInterval(() => this.flush(false), 40);
  }
  move(x: number, y: number) {
    const s = this.stroke;
    if (!s) {
      // Laser pointer: moving without pressing still points.
      if (this.who().tool === 'laser') {
        this.down(x, y);
      }
      return;
    }
    const lx = s.pts[s.pts.length - 2],
      ly = s.pts[s.pts.length - 1];
    if (Math.abs(lx - x) + Math.abs(ly - y) < 0.0015) return;
    const tool = this.who().tool;
    if (tool === 'arrow' || tool === 'rect') {
      // Only the start and the current end matter.
      if (s.pts.length > 2) s.pts.splice(2);
      s.pts.push(r(x), r(y));
      s.sent = Math.min(s.sent, 2);
      return;
    }
    s.pts.push(r(x), r(y));
    if (tool === 'laser' && s.pts.length > 60) {
      const cut = s.pts.length - 48;
      s.pts.splice(0, cut);
      s.sent = Math.max(0, s.sent - cut);
    }
  }
  up() {
    if (!this.stroke) return;
    if (this.who().tool === 'laser') return; // the pointer keeps going until the mouse leaves
    this.flush(true);
  }
  leave() {
    if (this.stroke) this.flush(true);
  }
  private flush(end: boolean) {
    const s = this.stroke;
    if (!s) return;
    const w = this.who();
    const shape = w.tool === 'arrow' || w.tool === 'rect';
    if (shape && s.pts.length > 2 && s.sent > 0) {
      // Shapes: send the new end as a fresh stroke state (undo the old, draw the new) is heavy; instead resend all.
      this.out({ t: 'undo', id: s.id });
      s.sent = 0;
    }
    const pts = s.pts.slice(s.sent);
    if (pts.length || end) this.out({ t: 'ink', id: s.id, by: w.by, name: w.name, tool: w.tool, color: w.color, pts, end });
    s.sent = s.pts.length;
    if (end) {
      clearInterval(this.timer);
      this.stroke = undefined;
    }
  }
  stop() {
    clearInterval(this.timer);
    this.stroke = undefined;
  }
}

const r = (v: number) => Math.round(Math.min(1, Math.max(0, v)) * 10000) / 10000;
