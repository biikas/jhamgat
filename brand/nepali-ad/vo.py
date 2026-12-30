import sys, os, subprocess
sys.path.insert(0,'/private/tmp/claude-501/s/343839952929/scratchpad/el')
from env import client
from elevenlabs import VoiceSettings
from script import VOICES, LINES
os.makedirs('vo', exist_ok=True)
for i,(sc,t,who,txt) in enumerate(LINES):
    prev = LINES[i-1][3] if i and LINES[i-1][2]==who else None
    a=client.text_to_speech.convert(text=txt, voice_id=VOICES[who], model_id='eleven_v4', language_code='ne',
        output_format='mp3_44100_192', previous_text=prev, voice_settings=VoiceSettings(stability=0.45, similarity_boost=0.8))
    open(f'vo/{i:02d}_{who}.mp3','wb').write(b''.join(a))
    d=float(subprocess.check_output(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',f'vo/{i:02d}_{who}.mp3']))
    nxt = LINES[i+1][1] if i+1<len(LINES) else 60
    print(f'{i:02d} {who:8s} start {t:5.1f} dur {d:4.1f} ends {t+d:5.1f} next {nxt:5.1f}', 'OVERLAP' if t+d>nxt-0.15 else '')
