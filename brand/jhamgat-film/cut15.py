# 15 s cut-down from the 60 s master: segments on beat boundaries, short audio crossfades.
import subprocess, os
ROOT = os.path.dirname(os.path.abspath(__file__)); src = ROOT + '/out/Jhamgat-Film-60s.mp4'
SEG = [(6.0, 8.0), (10.0, 11.5), (17.5, 19.0), (25.0, 27.0), (36.0, 39.5), (52.0, 53.0), (56.5, 60.0)]
parts = []; fc = []
for i, (a, b) in enumerate(SEG):
    fc.append(f'[0:v]trim={a}:{b},setpts=PTS-STARTPTS[v{i}]')
    fade = 0.03
    fc.append(f'[0:a]atrim={a}:{b},asetpts=PTS-STARTPTS,afade=t=in:d={fade},afade=t=out:st={b-a-fade}:d={fade}[a{i}]')
    parts.append(f'[v{i}][a{i}]')
fc.append(''.join(parts) + f'concat=n={len(SEG)}:v=1:a=1[v][a]')
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', src, '-filter_complex', ';'.join(fc), '-map', '[v]', '-map', '[a]',
                '-c:v', 'libx264', '-crf', '16', '-preset', 'slow', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '256k', ROOT + '/out/Jhamgat-Film-15s.mp4'], check=True)
print('ok')
