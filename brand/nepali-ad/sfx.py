import sys; sys.path.insert(0,'/private/tmp/claude-501/s/343839952929/scratchpad/el')
from env import client
from concurrent.futures import ThreadPoolExecutor
S = {
 'ambience': ('Cozy busy Nepali momo restaurant ambience, soft chatter, plates and cutlery, warm, no music', 12, True),
 'paper_drop': ('A paper restaurant bill slip fluttering down and landing on a wooden table with a light slap', 1.5, False),
 'record_scratch': ('Comedic record scratch freeze moment, short', 1.0, False),
 'whoosh': ('Fast clean modern UI whoosh transition, airy, premium', 0.8, False),
 'whoosh_big': ('Big cinematic swoosh into a deep soft bass hit, commercial logo reveal', 2.0, False),
 'camera': ('Smartphone camera shutter click', 0.6, False),
 'scan': ('Futuristic soft digital scanning sweep sound, sparkly, short', 1.4, False),
 'tick': ('Soft satisfying UI tap tick, bubbly', 0.5, False),
 'success': ('Bright happy payment success chime, two notes, modern app', 1.2, False),
 'thunder': ('Sharp close lightning crack followed by a rolling thunder rumble', 3.0, False),
 'dice': ('Plastic ludo dice rolling and landing on a board', 1.2, False),
 'chess': ('Wooden chess piece placed firmly on a board, single click', 0.6, False),
 'cards': ('Playing cards quickly shuffled and dealt', 1.2, False),
 'pop': ('Cute bubbly pop, cartoon', 0.5, False),
 'confetti': ('Party popper bang with confetti and a small crowd cheer and laugh', 2.5, False),
 'typing': ('Soft smartphone keyboard typing taps, quick', 1.5, False),
 'sparkle': ('Magical sparkle shimmer, light and quick', 1.2, False),
}
def gen(item):
    k,(p,d,loop)=item
    a=client.text_to_sound_effects.convert(text=p, duration_seconds=d, prompt_influence=0.5, loop=loop, model_id='eleven_text_to_sound_v3')
    open(f'sfx/{k}.mp3','wb').write(b''.join(a)); return k
with ThreadPoolExecutor(4) as ex:
    for k in ex.map(gen, S.items()): print('ok', k)
