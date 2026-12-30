import { Fragment, ReactNode } from 'react';

// WhatsApp-style text: links, *bold*, _italic_, ~strike~, `code`, ```blocks``` and @mentions.
// Everything is built as React elements (never HTML strings), so message text can't inject markup.

const LINK = /\b((?:https?:\/\/|www\.)[^\s<>()]+[^\s<>().,!?;:'"\]])/gi;
const INLINE = /(\*[^*\n]+\*|_[^_\n]+_|~[^~\n]+~|`[^`\n]+`)/g;

export const desktop = location.protocol === 'jhamgat:';

/** Only emoji (up to 3): shown large, like the phone app. */
export function emojiOnly(text?: string) {
  if (!text) return false;
  const t = text.trim();
  if (!t || t.length > 24) return false;
  const stripped = t.replace(/[\p{Extended_Pictographic}\p{Emoji_Component}\u200d\ufe0f\s]/gu, '');
  if (stripped) return false;
  const count = [...new Intl.Segmenter(undefined, { granularity: 'grapheme' }).segment(t)].filter((s) => s.segment.trim()).length;
  return count > 0 && count <= 3;
}

function inline(text: string, mentions: string[], key: string): ReactNode[] {
  const out: ReactNode[] = [];
  text.split(INLINE).forEach((part, i) => {
    if (!part) return;
    const k = key + '.' + i;
    const inner = part.slice(1, -1);
    if (part.length > 2 && /^\*.*\*$/.test(part)) out.push(<b key={k}>{inner}</b>);
    else if (part.length > 2 && /^_.*_$/.test(part) && !/^_+$/.test(part)) out.push(<em key={k}>{inner}</em>);
    else if (part.length > 2 && /^~.*~$/.test(part)) out.push(<s key={k}>{inner}</s>);
    else if (part.length > 2 && /^`.*`$/.test(part)) out.push(<code key={k}>{inner}</code>);
    else out.push(...withMentions(part, mentions, k));
  });
  return out;
}

function withMentions(text: string, mentions: string[], key: string): ReactNode[] {
  if (!mentions.length) return [text];
  const names = mentions
    .filter(Boolean)
    .sort((a, b) => b.length - a.length)
    .map((n) => n.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
  const re = new RegExp('(@(?:' + names.join('|') + '))', 'g');
  const whole = new RegExp('^@(?:' + names.join('|') + ')$');
  return text.split(re).map((p, i) =>
    whole.test(p) ? (
      <span className="mention" key={key + 'm' + i}>
        {p}
      </span>
    ) : (
      <Fragment key={key + 'm' + i}>{p}</Fragment>
    ),
  );
}

function linkify(text: string, mentions: string[], key: string): ReactNode[] {
  const out: ReactNode[] = [];
  let last = 0;
  for (const m of text.matchAll(LINK)) {
    const start = m.index!;
    if (start > last) out.push(...inline(text.slice(last, start), mentions, key + last));
    const href = m[0].startsWith('www.') ? 'https://' + m[0] : m[0];
    out.push(
      <a key={key + 'l' + start} href={href} target="_blank" rel="noreferrer noopener" onClick={(e) => e.stopPropagation()}>
        {m[0]}
      </a>,
    );
    last = start + m[0].length;
  }
  if (last < text.length) out.push(...inline(text.slice(last), mentions, key + last));
  return out;
}

export function Rich({ text, mentions = [] }: { text: string; mentions?: string[] }) {
  // ```code blocks``` first, then lines.
  const blocks = text.split(/```/);
  return (
    <span className="rich">
      {blocks.map((block, bi) =>
        bi % 2 ? (
          <pre key={bi}>{block.replace(/^\n/, '')}</pre>
        ) : (
          <Fragment key={bi}>{linkify(block, mentions, 'b' + bi)}</Fragment>
        ),
      )}
    </span>
  );
}

/** First link in a message, for the "open link" action. */
export function firstLink(text?: string) {
  const m = text?.match(LINK);
  return m ? (m[0].startsWith('www.') ? 'https://' + m[0] : m[0]) : undefined;
}
