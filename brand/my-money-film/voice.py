"""Narration: macOS `say` (Samantha), slower and warmed up so it sits in a soft, ad-style mix."""
import json
import subprocess

from script import SCENES

# High-pass the rumble, tame the harsh 3 kHz edge, add body, gentle compression and a little room.
CHAIN = ("highpass=f=85,lowpass=f=10500,equalizer=f=180:t=q:w=1.0:g=2.5,equalizer=f=3200:t=q:w=1.2:g=-3,"
         "equalizer=f=7000:t=q:w=1.0:g=-2,acompressor=threshold=-21dB:ratio=2.5:attack=12:release=180:makeup=2,"
         "aecho=0.85:0.5:35|70:0.10|0.06")

out = {}
for sid, *_ , text, _shots in [(s[0], s[1], s[2], s[3], s[4], s[5]) for s in SCENES]:
    aiff, wav = f"build/voice/{sid}.aiff", f"build/voice/{sid}.wav"
    subprocess.run(["say", "-v", "Samantha", "-r", "156", "-o", aiff, text], check=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", aiff, "-af", CHAIN, "-ar", "44100", "-ac", "1", wav], check=True)
    d = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", wav],
                             capture_output=True, text=True).stdout)
    out[sid] = d
json.dump(out, open("build/voice/durations.json", "w"), indent=1)
print({k: round(v, 1) for k, v in out.items()}, "total", round(sum(out.values()), 1))
