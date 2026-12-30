import sys; sys.path.insert(0,'/private/tmp/claude-501/s/343839952929/scratchpad/el')
from env import client
a=client.music.compose(model_id='music_v2_5', music_length_ms=62000, force_instrumental=True,
  prompt=("Premium TV commercial underscore, modern Nepali pop fusion, 112 BPM. Bright madal groove with tight claps and "
          "sub bass, plucked sarangi hook and warm Rhodes chords. 0-9s playful sparse intro with a light tension build, "
          "at 9s a punchy drop into a confident uplifting groove, 26-42s fast energetic montage section with risers and "
          "hits, 42-48s warm friendly breakdown, 48-62s anthemic resolved outro ending on a clean final hit. "
          "Leaves space for voice-over, no vocals."))
open('music.mp3','wb').write(b''.join(a)); print('ok')
