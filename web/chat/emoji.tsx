import { useEffect, useMemo, useRef, useState } from 'react';
import { Search, X } from 'lucide-react';

// A compact emoji set with search words. "emoji words|emoji words" per category.
const DATA: [string, string][] = [
  ['Smileys', '😀 grin happy smile|😃 smile happy|😄 laugh happy|😁 grin beam|😆 laugh lol|😅 sweat nervous|🤣 rofl laugh|😂 joy tears laugh lol|🙂 slight smile|😉 wink|😊 blush happy|😇 angel innocent|🥰 love hearts|😍 heart eyes love|🤩 star struck wow|😘 kiss|😋 yum tasty|😛 tongue|😜 wink tongue crazy|🤪 zany crazy|😎 cool sunglasses|🤓 nerd|🥳 party celebrate|😏 smirk|😒 unamused|😔 pensive sad|😟 worried|😕 confused|🙁 frown|😢 cry sad tear|😭 sob cry|😤 huff angry|😠 angry|😡 rage angry|🤯 mind blown|😳 flushed|🥺 pleading please|😱 scream shock|😨 fear|😓 sweat|🤗 hug|🤔 think hmm|🤭 oops giggle|🤫 shush quiet|🙄 eye roll|😴 sleep tired|🤤 drool|😷 mask sick|🤒 sick fever|🤕 hurt|🤑 money rich|🤠 cowboy|😈 devil|👻 ghost|💀 skull dead|🤡 clown|💩 poop|🤖 robot|👽 alien|😺 cat smile|🙈 see no evil monkey|🙉 hear no evil|🙊 speak no evil'],
  ['Gestures', '👍 thumbs up yes ok like|👎 thumbs down no|👌 ok perfect|✌️ peace victory|🤞 fingers crossed luck|🤟 love you|🤘 rock|🤙 call me|👈 left|👉 right|👆 up|👇 down|☝️ point up|✋ hand stop|🖐️ hand|👋 wave hi bye hello|👏 clap applause|🙌 raise hands hooray|🤝 handshake deal|🙏 pray please thanks namaste|💪 strong muscle|✍️ write|🫶 heart hands love|🤲 palms|👀 eyes look|🧠 brain smart|🫡 salute'],
  ['Hearts', '❤️ heart love red|🧡 orange heart|💛 yellow heart|💚 green heart|💙 blue heart|💜 purple heart|🖤 black heart|🤍 white heart|🤎 brown heart|💔 broken heart|❤️‍🔥 heart fire|💕 two hearts|💞 revolving hearts|💓 beating heart|💗 growing heart|💖 sparkle heart|💘 cupid|💝 gift heart|💯 hundred perfect|💥 boom|💫 dizzy|💬 speech chat|💤 zzz sleep'],
  ['Food', '🥟 momo dumpling|🍛 dal bhat curry rice|🍚 rice|🍜 noodles thukpa|🍲 stew pot|🍗 chicken leg|🍖 meat|🥩 steak|🍕 pizza|🍔 burger|🍟 fries|🌭 hotdog|🌮 taco|🥪 sandwich|🥗 salad|🍳 egg cooking|🥞 pancakes|🍞 bread|🧀 cheese|🍿 popcorn|🍩 donut|🍪 cookie|🎂 birthday cake|🍰 cake|🧁 cupcake|🍫 chocolate|🍬 candy|🍦 ice cream|🍎 apple|🍌 banana|🍊 orange|🍉 watermelon|🍇 grapes|🍓 strawberry|🥭 mango|🍍 pineapple|🥥 coconut|🌶️ chilli spicy|🧄 garlic|🧅 onion|🥔 potato|☕ coffee tea chiya|🍵 tea|🧋 boba|🥤 drink soda|🍺 beer|🍻 cheers beers|🥂 cheers champagne|🍷 wine|🥃 whisky|🧃 juice|🥛 milk|💧 water'],
  ['Activities', '⚽ football soccer futsal|🏀 basketball|🏏 cricket|🏐 volleyball|🏸 badminton|🏓 ping pong|🎾 tennis|⛳ golf|🏆 trophy win|🥇 gold medal first|🎮 game controller|🎲 dice ludo|♟️ chess|🃏 cards callbreak|🎯 target|🎳 bowling|🎤 mic karaoke sing|🎧 headphones music|🎸 guitar|🎹 piano|🥁 drum|🎬 movie film|🎟️ ticket|🎨 art paint|📸 camera photo|🎉 party tada celebrate|🎊 confetti|🎈 balloon|🎁 gift present|🪁 kite dashain|🪔 diya tihar|🧧 envelope|🏃 run|🚶 walk|🧘 yoga|🏋️ gym|🚴 cycle bike|🏊 swim|🧗 climb|🥾 hiking boot trek'],
  ['Travel', '🏔️ mountain himalaya|⛰️ mountain|🗻 everest fuji|🏕️ camping|🏞️ park|🌄 sunrise mountain|🌅 sunrise|🌇 sunset|🏖️ beach|🏝️ island|🛕 temple mandir|🕌 mosque|⛪ church|🏯 castle|🏠 home house|🏢 office|🏫 school|🏥 hospital|🚗 car|🚕 taxi|🚌 bus|🏍️ motorbike|🛵 scooter|🚲 bicycle|✈️ plane flight|🚁 helicopter|🚂 train|⛵ boat|🚀 rocket|🗺️ map|🧭 compass|📍 pin location|⛽ fuel|🚦 traffic|🌍 earth world|☀️ sun|🌙 moon night|⭐ star|🌈 rainbow|☁️ cloud|🌧️ rain|⛈️ storm|❄️ snow cold|🔥 fire lit hot|🌸 flower|🌹 rose|🌻 sunflower|🍀 clover luck|🌳 tree|🐶 dog|🐱 cat|🐮 cow|🐐 goat|🐘 elephant|🐅 tiger|🦏 rhino|🐒 monkey|🐦 bird|🦋 butterfly'],
  ['Objects', '📱 phone mobile|💻 laptop|⌚ watch|📷 camera|🔋 battery|💡 idea bulb|🔑 key|🔒 lock|📌 pin|📎 clip|✏️ pencil|📝 note memo|📚 books study|📅 calendar date|⏰ alarm clock|⏳ hourglass wait|💰 money bag|💵 cash dollar|💳 card|🧾 receipt bill|🛒 cart shopping|🛍️ shopping bags|🎓 graduation|💼 work briefcase|📦 package|✉️ mail|📣 announce|🔔 bell notify|🎵 music note|🔍 search|⚙️ settings|🧰 tools|💊 medicine|🩺 doctor'],
  ['Symbols', '✅ check done yes|☑️ checkbox|✔️ tick|❌ cross no wrong|❗ exclamation|❓ question|⚠️ warning|🚫 no prohibited|♻️ recycle|➕ plus add|➖ minus|➡️ right arrow|⬅️ left arrow|⬆️ up|⬇️ down|🔄 repeat refresh|🆗 ok|🆕 new|🆒 cool|🔴 red circle|🟢 green circle|🟡 yellow circle|🔵 blue circle|⭕ circle|💲 dollar|#️⃣ hash|🕉️ om|☸️ dharma wheel|☮️ peace'],
  ['Flags', '🇳🇵 nepal|🇮🇳 india|🇨🇳 china|🇧🇩 bangladesh|🇱🇰 sri lanka|🇯🇵 japan|🇰🇷 korea|🇦🇺 australia|🇺🇸 usa america|🇬🇧 uk britain|🇨🇦 canada|🇦🇪 uae dubai|🇶🇦 qatar|🇲🇾 malaysia|🏳️ white flag|🏁 finish flag|🚩 red flag'],
];

type E = { e: string; words: string; cat: string };
const ALL: E[] = DATA.flatMap(([cat, list]) =>
  list.split('|').map((item) => {
    const [e, ...w] = item.split(' ');
    return { e, words: w.join(' '), cat };
  }),
);

const RECENT_KEY = 'jw-emoji-recent';
export const recentEmoji = (): string[] => {
  try {
    return JSON.parse(localStorage.getItem(RECENT_KEY) || '[]');
  } catch {
    return [];
  }
};
function remember(e: string) {
  const next = [e, ...recentEmoji().filter((x) => x !== e)].slice(0, 24);
  localStorage.setItem(RECENT_KEY, JSON.stringify(next));
}
/** The six quick reactions: your most recent first, topped up with the usual ones. */
export function quickReactions() {
  const base = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
  return [...new Set([...recentEmoji().slice(0, 2), ...base])].slice(0, 6);
}

export function EmojiPicker({ choose, close, title = 'Emoji', embedded }: { choose: (e: string) => void; close: () => void; title?: string; embedded?: boolean }) {
  const [q, setQ] = useState('');
  const [tab, setTab] = useState(recentEmoji().length ? 'Recent' : 'Smileys');
  const input = useRef<HTMLInputElement>(null);
  const box = useRef<HTMLDivElement>(null);
  useEffect(() => input.current?.focus(), []);
  useEffect(() => {
    if (embedded) return;
    const away = (e: MouseEvent) => {
      if (box.current && !box.current.contains(e.target as Node)) close();
    };
    const t = setTimeout(() => document.addEventListener('mousedown', away), 0);
    return () => {
      clearTimeout(t);
      document.removeEventListener('mousedown', away);
    };
  }, [close, embedded]);
  const shown = useMemo(() => {
    const term = q.trim().toLowerCase();
    if (term) return ALL.filter((x) => x.words.includes(term) || x.cat.toLowerCase().startsWith(term)).map((x) => x.e);
    if (tab === 'Recent') return recentEmoji();
    return ALL.filter((x) => x.cat === tab).map((x) => x.e);
  }, [q, tab]);
  const pick = (e: string) => {
    remember(e);
    choose(e);
  };
  const cats = [...(recentEmoji().length ? ['Recent'] : []), ...DATA.map(([c]) => c)];
  const icons: Record<string, string> = {
    Recent: '🕘', Smileys: '😀', Gestures: '👋', Hearts: '❤️', Food: '🥟', Activities: '⚽', Travel: '🏔️', Objects: '💡', Symbols: '✅', Flags: '🇳🇵',
  };
  return (
    <div className={'emoji-picker' + (embedded ? ' embedded' : '')} ref={box} role="dialog" aria-label={title} onClick={(e) => e.stopPropagation()}>
      <label className="search">
        <Search />
        <input
          ref={input}
          placeholder="Search emoji"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter' && shown[0]) pick(shown[0]);
            if (e.key === 'Escape') {
              e.stopPropagation();
              close();
            }
          }}
        />
        {!embedded && (
          <button aria-label="Close emoji" onClick={close}>
            <X />
          </button>
        )}
      </label>
      {!q && (
        <div className="emoji-tabs" role="tablist">
          {cats.map((c) => (
            <button key={c} title={c} className={tab === c ? 'active' : ''} onClick={() => setTab(c)}>
              {icons[c]}
            </button>
          ))}
        </div>
      )}
      <small>{q ? 'Results' : tab}</small>
      <div className="emoji-grid">
        {shown.map((e) => (
          <button key={e} onClick={() => pick(e)} title={ALL.find((x) => x.e === e)?.words.split(' ')[0]}>
            {e}
          </button>
        ))}
        {!shown.length && <p>No emoji found.</p>}
      </div>
    </div>
  );
}
