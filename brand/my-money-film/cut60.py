"""60-second vertical cut (Reels / TikTok): the highlights, one or two captions per scene, music fitted.

Run: python3 cut60.py   ->  build/My-Money-60s-vertical.mp4
"""
import os

import render as R
import music_ne

SHORT = [  # (scene id from script.py, screens, [(Nepali, English)])
    ("intro", ["10_overview"], [("झमगटमा नयाँ: My Money", "New in Jhamgat: My Money"),
                                ("तपाईंको नगद, बैंक र वालेट, एकै ठाउँमा।", "Your cash, bank and wallets, in one place.")]),
    ("start", ["02_intro", "04_cash_filled"], [("हातमा भएको नगदबाट सुरु गर्नुहोस्।", "Start with the cash in your hand."),
                                               ("यो तपाईंलाई मात्र देखिन्छ।", "Only you can see it.")]),
    ("add", ["50_add_calc", "51_picker"], [("खर्च, आम्दानी वा ट्रान्सफर: सेकेन्डमै।", "Spending, income or a transfer, in seconds.")]),
    ("overview", ["10_overview", "11_overview2"], [("एकै नजरमा: कति छ, कति तिर्नु छ, कति आउँदैछ।", "At a glance: what you have, owe, and get back.")]),
    ("groups", ["20_bill_record", "22_confirm_sheet"], [("साथीहरूको बिल एकपटक मात्र गनिन्छ।", "Group bills are counted once."),
                                                        ("तपाईंको आफ्नो भाग मात्र खर्च हो।", "Only your own share is your spending.")]),
    ("records", ["16_asoj_calendar", "15_asoj_daily"], [("नेपाली पात्रो अनुसार दिनदिनैको हिसाब।", "Day by day, on the Nepali calendar.")]),
    ("stats", ["18_stats_asoj", "19_budget_asoj"], [("पैसा कहाँ गयो? मासिक बजेट पनि।", "Where your money goes, plus monthly budgets.")]),
    ("loans", ["60_loans"], [("सापटी दिनुभयो वा लिनुभयो? सबै निजी।", "Money lent or borrowed, kept private.")]),
    ("outro", ["10_overview"], [("आजै Jhamgat अपडेट गर्नुहोस्।", "Update Jhamgat today.")]),
]

by_id = {s[0]: s for s in R.SCENES}
R.CAPTIONS = {sid: caps for sid, _, caps in SHORT}
R.durations = {sid: sum(R.read_time(*c) for c in caps) for sid, _, caps in SHORT}
timeline, t = [], 0.0
for sid, shots, caps in SHORT:
    base = by_id[sid]
    sc = (sid, base[1], base[2], base[3], base[4], shots)
    # a little extra room where the screen is rich (calendar, budget) and to hold the end card
    d = R.durations[sid] + R.LEAD + R.TAIL + {"outro": 3.7, "records": 0.8, "stats": 0.8}.get(sid, 0)
    timeline.append((sc, t, t + d, t + R.LEAD))
    t += d
R.timeline, R.TOTAL = timeline, t
R.scene_cache.clear()

import render_vertical as V  # noqa: E402  (vertical layout; uses the patched timeline)

V.R.timeline, V.R.TOTAL = timeline, t
music_ne.FORM = music_ne.FORM[2:]  # one santoor bar, then the flute: a quicker start for social


def main():
    wav = os.path.join(R.BUILD, "soundtrack_60.wav")
    R.audio(wav)
    out = os.path.join(R.BUILD, "My-Money-60s-vertical.mp4")
    only = os.environ.get("FRAMES")
    if only:
        for f in only.split(","):
            V.frame(int(f)).save(os.path.join(R.BUILD, f"cut_{f}.png"))
        return
    import subprocess
    nframes = int(t * V.FPS)
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{V.W}x{V.H}",
                          "-r", str(V.FPS), "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "medium", "-crf", "20",
                          "-pix_fmt", "yuv420p", "-profile:v", "high", "-level", "4.1", "-c:a", "aac", "-b:a", "160k",
                          "-shortest", "-movflags", "+faststart", out], stdin=subprocess.PIPE)
    for n in range(nframes):
        p.stdin.write(V.frame(n).tobytes())
    p.stdin.close()
    p.wait()
    print("wrote", out, f"{t:.1f}s")


if __name__ == "__main__":
    print(f"cut length {t:.1f}s:", ", ".join(f"{s[0][0]} {s[2]-s[1]:.1f}" for s in timeline))
    main()
