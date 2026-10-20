"""Shared timeline for the Jhamgat launch film. Scenes are aligned to bars of a 108 BPM track."""
BPM = 108
BEAT = 60.0 / BPM
BAR = 4 * BEAT  # 2.222 s

def bars(n):
    return n * BAR

SCENES = [  # name, start, end
    ("intro", bars(0), bars(2)),
    ("problem", bars(2), bars(4)),
    ("plan", bars(4), bars(6)),
    ("bill", bars(6), bars(9)),
    ("pay", bars(9), bars(12)),
    ("confirm", bars(12), bars(14)),
    ("paid", bars(14), bars(16)),
    ("live", bars(16), bars(18)),
    ("chat", bars(18), bars(20)),
    ("community", bars(20), bars(22)),
    ("outro", bars(22), bars(25)),
]
S = {n: (a, b) for n, a, b in SCENES}
MUSIC_END = bars(25)
DURATION = MUSIC_END + 1.2  # hold the end card while the last chime rings out

# Moments that have both a picture and a sound (seconds).
EV = {
    "logo_hit": 0.9,
    "wordmark": 1.45,
    "tagline": 2.25,
    "problem_l1": S["problem"][0] + 0.25,
    "problem_l2": S["problem"][0] + 1.05,
    "bubbles": [S["problem"][0] + 1.75 + i * 0.45 for i in range(4)],
    "plan_tap": S["plan"][0] + 1.0,
    "plan_callout": S["plan"][0] + 1.45,
    "bill_tap": S["bill"][0] + 2.55,
    "bill_switch": S["bill"][0] + 2.85,
    "bill_callout": S["bill"][0] + 3.55,
    "pay_tap": S["pay"][0] + 2.6,
    "pay_switch": S["pay"][0] + 2.9,
    "pay_confetti": S["pay"][0] + 3.15,
    "confirm_tap": S["confirm"][0] + 1.6,
    "confirm_pill": S["confirm"][0] + 1.9,
    "paid_callout": S["paid"][0] + 1.0,
    "live_drop": S["live"][0] + 0.55,
    "chat_switch": S["chat"][0] + 1.9,
    "chat_callout": S["chat"][0] + 2.3,
    "community_callout": S["community"][0] + 1.1,
    "community_plus": [S["community"][0] + 2.0 + i * 0.32 for i in range(5)],
    "outro_logo": S["outro"][0] + 0.45,
    "outro_rows": [S["outro"][0] + 2.3 + i * 0.28 for i in range(4)],
    "outro_promise": S["outro"][0] + 3.8,
    "outro_badge": S["outro"][0] + 4.6,
}
