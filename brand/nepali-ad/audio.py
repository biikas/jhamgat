"""Final sound mix: voices (polished), ElevenLabs music ducked under the voices, restaurant ambience, synced SFX."""
import json, subprocess, os
ROOT = os.path.dirname(os.path.abspath(__file__))
T = json.load(open(ROOT + '/timing.json'))
SFX = [  # (file, time s, volume)
    ('paper_drop', 0.55, 0.9), ('record_scratch', 9.42, 0.75), ('whoosh', 10.75, 0.6), ('whoosh', 11.85, 0.8),
    ('camera', 12.38, 0.9), ('scan', 12.55, 0.55),
    ('tick', 14.05, 0.6), ('tick', 14.38, 0.6), ('tick', 14.72, 0.6), ('tick', 15.06, 0.6), ('tick', 15.39, 0.6),
    ('whoosh', 16.62, 0.6), ('whoosh', 18.95, 0.45), ('whoosh', 21.62, 0.6), ('tick', 23.7, 0.6), ('tick', 24.4, 0.6),
    ('success', 25.0, 0.8), ('whoosh', 26.22, 0.6), ('typing', 26.5, 0.5), ('thunder', 29.0, 0.95),
    ('dice', 30.55, 0.8), ('chess', 31.85, 0.9), ('cards', 33.05, 0.8), ('whoosh', 34.32, 0.6),
    ('pop', 35.9, 0.55), ('pop', 36.12, 0.55), ('pop', 36.34, 0.55), ('sparkle', 37.55, 0.6), ('whoosh', 39.93, 0.5),
    ('whoosh', 41.8, 0.6), ('pop', 42.3, 0.6), ('pop', 42.7, 0.6), ('pop', 43.1, 0.6), ('confetti', 46.25, 0.85),
    ('whoosh_big', 48.3, 0.9), ('sparkle', 51.35, 0.45), ('pop', 54.65, 0.6), ('success', 56.3, 0.55),
]

def main():
    ins, f = [], []
    n = 0
    vo_labels = []
    for o in T:
        ins += ['-i', ROOT + '/' + o['file']]; ms = int(o['start'] * 1000)
        f.append(f'[{n}:a]aresample=48000,highpass=f=85,acompressor=threshold=0.12:ratio=3:attack=5:release=120,'
                 f'equalizer=f=3200:t=q:w=1.2:g=2.5,equalizer=f=250:t=q:w=1:g=-2,adelay={ms}|{ms}[v{n}]')
        vo_labels.append(f'[v{n}]'); n += 1
    f.append(''.join(vo_labels) + f'amix=inputs={len(vo_labels)}:normalize=0,volume=1.15,asplit=2[vo][sc]')
    ins += ['-i', ROOT + '/music.mp3']; f.append(f'[{n}:a]aresample=48000,volume=0.3,afade=t=out:st=58.6:d=1.4[mu]'); n += 1
    f.append('[mu][sc]sidechaincompress=threshold=0.02:ratio=8:attack=15:release=450[duck]')
    # ambience under the two restaurant scenes
    ins += ['-stream_loop', '-1', '-i', ROOT + '/sfx/ambience.mp3']
    f.append(f'[{n}:a]aresample=48000,atrim=0:60,volume=0.0,'
             "volume='if(lt(t,9.5),0.32*min(1,t/0.4)*min(1,(9.5-t)/0.3),if(between(t,41.86,48.4),0.28*min(1,(t-41.86)/0.3)*min(1,(48.4-t)/0.4),0))':eval=frame[amb0]")
    # the first volume=0 is overwritten by the expression filter's own gain: keep it simple
    f[-1] = f[-1].replace('volume=0.0,', '')
    f[-1] = f[-1].replace('[amb0]', '[amb]'); n += 1
    sfx_labels = []
    for k, (name, t, vol) in enumerate(SFX):
        ins += ['-i', f'{ROOT}/sfx/{name}.mp3']; ms = int(t * 1000)
        f.append(f'[{n}:a]aresample=48000,volume={vol},adelay={ms}|{ms}[s{k}]'); sfx_labels.append(f'[s{k}]'); n += 1
    f.append(''.join(sfx_labels) + f'amix=inputs={len(sfx_labels)}:normalize=0,volume=0.8[fx]')
    f.append('[duck][amb][fx][vo]amix=inputs=4:normalize=0,atrim=0:60,alimiter=limit=0.95,loudnorm=I=-14:TP=-1.0:LRA=10[out]')
    os.makedirs(ROOT + '/build', exist_ok=True)
    subprocess.check_call(['ffmpeg', '-v', 'error', '-y', *ins, '-filter_complex', ';'.join(f), '-map', '[out]', '-ar', '48000', '-ac', '2',
                           ROOT + '/build/mix.wav'])
    print('mix ok')

if __name__ == '__main__':
    main()
