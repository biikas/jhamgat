import sys; sys.path.insert(0,'/private/tmp/claude-501/s/343839952929/scratchpad/el')
from env import client
from elevenlabs import VoiceSettings
from script import VOICES, LINES
for i in map(int, sys.argv[1:]):
    sc,t,who,txt=LINES[i]
    for k in range(4):
        a=b''.join(client.text_to_speech.convert(text=txt, voice_id=VOICES[who], model_id='eleven_v4', language_code='ne', output_format='mp3_44100_192', voice_settings=VoiceSettings(stability=0.5, similarity_boost=0.8)))
        f=f'vo/_t{i}.mp3'; open(f,'wb').write(a)
        r=client.speech_to_text.convert(file=open(f,'rb'), model_id='scribe_v2', language_code='ne').text
        print(i,k,r)
        if (('झमगट' in r or 'झमघट' in r) or ('झम' not in txt)) and ('बाट' in r or 'बाट' not in txt):
            import os; os.replace(f, f'vo/{i:02d}_{who}.mp3'); break
