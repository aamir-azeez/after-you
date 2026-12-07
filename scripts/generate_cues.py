"""Generate After You's synthesised world cues: bell, pop, bird calls and the
quiet UI confirmations (a toggle's tick, Pollen's sparkle, a purchase), the pad
press and release and the placed click. The other sounds are ElevenLabs takes
shipped as WAV files (ASSETS-LICENSE.md).

Run with Python 3.11+, standard library only. No recordings, samples or network:
    python scripts/generate_cues.py            # rebuild every cue, refuse any drift
    python scripts/generate_cues.py --only tick --accept
Each cue is one render function plus its pinned SHA-256 in APPROVED. To change a
sound, edit its recipe, run with --accept, listen, then paste the printed hash
into APPROVED; scripts/test_cues.py fails while the shipped file, the recipe and
the pin disagree. Levels, pitch ranges and which event plays which cue live in
game/services/sound_cues.gd, not here; every file is peak-normalised except the loudness-matched ones (G_*).
"""
from __future__ import annotations

import argparse
import hashlib
import io
import math
from pathlib import Path
import random
import struct
import wave

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / "game" / "assets" / "audio"
PEAK_DBFS = -10.0


# ---- building blocks ----------------------------------------------------------
class Biquad:
    """RBJ cookbook filter: "lp", "hp", "bp" (constant 0 dB peak gain) or
    "hs", a high shelf of gain_db above freq."""

    def __init__(self, kind: str, freq: float, q: float = 0.707, gain_db: float = 0.0):
        self.kind, self.q, self.gain_db = kind, q, gain_db
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0
        self.set(freq)

    def set(self, freq: float) -> None:
        w = 2 * math.pi * min(freq, RATE * 0.45) / RATE
        cw, alpha = math.cos(w), math.sin(w) / (2 * self.q)
        if self.kind == "hs":
            amp = 10 ** (self.gain_db / 40)
            root = 2 * math.sqrt(amp) * alpha
            b = (amp * ((amp + 1) + (amp - 1) * cw + root), -2 * amp * ((amp - 1) + (amp + 1) * cw),
                 amp * ((amp + 1) + (amp - 1) * cw - root))
            a0 = (amp + 1) - (amp - 1) * cw + root
            self.b = [x / a0 for x in b]
            self.a = (2 * ((amp - 1) - (amp + 1) * cw) / a0, ((amp + 1) - (amp - 1) * cw - root) / a0)
            return
        if self.kind == "lp":
            b = ((1 - cw) / 2, 1 - cw, (1 - cw) / 2)
        elif self.kind == "hp":
            b = ((1 + cw) / 2, -(1 + cw), (1 + cw) / 2)
        else:
            b = (alpha, 0.0, -alpha)
        a0 = 1 + alpha
        self.b = [x / a0 for x in b]
        self.a = ((-2 * cw) / a0, (1 - alpha) / a0)

    def __call__(self, x: float) -> float:
        y = self.b[0] * x + self.b[1] * self.x1 + self.b[2] * self.x2 - self.a[0] * self.y1 - self.a[1] * self.y2
        self.x2, self.x1, self.y2, self.y1 = self.x1, x, self.y1, y
        return y


def silence(seconds: float) -> list[float]:
    return [0.0] * int(seconds * RATE)


def noise(seconds: float, seed: int) -> list[float]:
    rng = random.Random(seed)
    return [rng.uniform(-1.0, 1.0) for _ in range(int(seconds * RATE))]


def tone(freq_at, seconds: float, env, harmonics=(1.0,)) -> list[float]:
    """Phase-integrated tone: freq_at(t) in Hz, env(t) amplitude."""
    out, phase = [], 0.0
    for i in range(int(seconds * RATE)):
        t = i / RATE
        phase += 2 * math.pi * freq_at(t) / RATE
        out.append(env(t) * sum(h * math.sin((k + 1) * phase) for k, h in enumerate(harmonics) if h))
    return out


def overlay(dest: list[float], src: list[float], at: float, gain: float = 1.0) -> None:
    start = int(at * RATE)
    for i, s in enumerate(src):
        if 0 <= start + i < len(dest):
            dest[start + i] += gain * s


def soft_onset(t: float, seconds: float) -> float:
    return math.sin(min(t / seconds, 1.0) * math.pi / 2)


def one_shot(samples: list[float], fade_ms: float = 4.0) -> list[float]:
    """Peak-normalise and fade both ends so the clip starts and ends at zero."""
    n = min(len(samples) // 2, int(fade_ms / 1000 * RATE))
    for i in range(n):
        f = math.sin(i / n * math.pi / 2) ** 2
        samples[i] *= f
        samples[-1 - i] *= f
    return normalise(samples)


def normalise(samples: list[float]) -> list[float]:
    peak = max(abs(s) for s in samples) or 1.0
    gain = 10 ** (PEAK_DBFS / 20) / peak
    return [s * gain for s in samples]


# ---- cues -------------------------------------------------------------------
def bell() -> list[float]:
    """A warm tower bell on C4: hum, prime, minor tierce, quint and nominal
    partials, each with its own decay and a slowly beating twin."""
    partials = ((0.5, 0.35, 3.0), (1.0, 0.5, 2.2), (1.2, 0.42, 1.8), (1.5, 0.22, 1.2),
                (2.0, 0.55, 1.5), (2.52, 0.18, 0.6), (3.0, 0.12, 0.4))
    out = silence(3.0)
    for ratio, amp, decay in partials:
        f = 261.63 * ratio
        for i in range(len(out)):
            t = i / RATE
            out[i] += amp * min(t / 0.002, 1.0) * math.exp(-t / decay) * (
                math.sin(2 * math.pi * f * t) + 0.5 * math.sin(2 * math.pi * (f + 0.7) * t))
    strike, bp = noise(0.02, 51), Biquad("bp", 3000, 2.0)
    overlay(out, [bp(x) * math.exp(-i / RATE / 0.004) for i, x in enumerate(strike)], 0.0, 0.6)
    tail = int(0.25 * RATE)
    for i in range(tail):
        out[-1 - i] *= i / tail
    return one_shot(out)


def pop() -> list[float]:
    """A soft bubble pop for an end-of-run reaction: a little rounded thump and a
    quick, gently rising plink, done in under a fifth of a second."""
    out = silence(0.2)
    overlay(out, tone(lambda t: 210.0, 0.05, lambda t: soft_onset(t, 0.004) * math.exp(-t / 0.012)), 0.0, 0.3)
    overlay(out, tone(lambda t: 640.0 * (1.0 + 0.8 * min(t / 0.05, 1.0) ** 1.4), 0.15,
                      lambda t: soft_onset(t, 0.003) * math.exp(-t / 0.028), (1.0, 0.18)), 0.006, 1.0)
    return one_shot(out)


def water_surge() -> list[float]:
    """Water rushing in as the tide turns: a filtered rush sweeping upward.
    Played lower, it reads as the water draining away."""
    src, bp, lp = noise(0.95, 71), Biquad("bp", 400, 0.8), Biquad("lp", 220)
    out = []
    for i, x in enumerate(src):
        u = i / len(src)
        bp.set(300 + 1300 * u)
        env = math.sin(math.pi * min(u / 0.35, 1.0) / 2) ** 2 * (1 - u) ** 1.3
        out.append(env * (bp(x) + 1.4 * lp(x)))
    return one_shot(out, 8.0)


def thunk(freq: float, seconds: float, decay: float) -> list[float]:
    """A soft, rounded knock of timber or iron on timber."""
    return tone(lambda t: freq * (1.0 - 0.15 * min(t / seconds, 1.0)), seconds,
                lambda t: soft_onset(t, 0.003) * math.exp(-t / decay), (1.0, 0.3))


def mellow(samples: list[float], cutoff: float = 5000.0) -> list[float]:
    """Takes the edge off for small speakers: a low-pass and a -6 dB shelf over 3 kHz."""
    lp, shelf = Biquad("lp", cutoff), Biquad("hs", 3000, 0.6, -6.0)
    return [shelf(lp(s)) for s in samples]


def tick() -> list[float]:
    """A soft wooden tick for a flipped toggle: a small knock and a faint click."""
    out = silence(0.08)
    overlay(out, thunk(620.0, 0.05, 0.009), 0.0, 1.0)
    click, bp = noise(0.008, 171), Biquad("bp", 1900, 2.0)
    overlay(out, [bp(x) * math.exp(-i / RATE / 0.0012) for i, x in enumerate(click)], 0.0, 0.5)
    return one_shot(mellow(out, 5000.0), 2.0)


def sparkle() -> list[float]:
    """Pollen arriving: three soft glints rising through C, E and G, each a
    little bell partial over its fundamental, quiet and quick."""
    out = silence(0.62)
    for n, f in enumerate((1046.5, 1318.51, 1567.98)):
        overlay(out, tone(lambda t, f=f: f, 0.42, lambda t: soft_onset(t, 0.003) * math.exp(-t / 0.085), (1.0, 0.0, 0.12)),
                n * 0.07, 0.8 - 0.12 * n)
    return one_shot(mellow(out, 6000.0))


def note(f: float, decay: float, dur: float, harm=(1.0, 0.18, 0.05)) -> list[float]:
    """One steady, soft-onset note with an exponential decay."""
    return tone(lambda t: f, dur, lambda t: soft_onset(t, 0.003) * math.exp(-t / decay), harm)


def droplet(f0: float, f1: float, dur: float, decay: float, harm=(1.0, 0.1)) -> list[float]:
    """A rounded blip whose pitch glides f0 to f1: the water drop, as a note."""
    return tone(lambda t: f0 + (f1 - f0) * min(t / dur, 1.0), dur,
                lambda t: soft_onset(t, 0.004) * math.exp(-t / decay), harm)


def fade_out(samples: list[float], seconds: float) -> list[float]:
    """A smooth cosine tail to exact silence over the last seconds."""
    n = int(seconds * RATE)
    for i in range(min(n, len(samples))):
        samples[-1 - i] *= math.sin(i / n * math.pi / 2) ** 2
    return samples


def louder(samples: list[float], gain: float) -> list[float]:
    """The loudness match against the clip each recipe replaced (set when it was chosen)."""
    return [s * gain for s in samples]


def pad_press(down: bool) -> list[float]:
    """A soft springy press (down) and its quieter, rising release (up)."""
    out = silence(0.3)

    def freq(t: float) -> float:
        wobble = 1 + 0.06 * math.sin(2 * math.pi * 22 * t) * math.exp(-t / 0.08)
        glide = (1 - 0.30 * (1 - math.exp(-t / 0.03))) if down else (0.8 * (1 + 0.22 * (1 - math.exp(-t / 0.03))))
        return 330.0 * glide * wobble

    decay = 0.07 if down else 0.055
    overlay(out, tone(freq, 0.29, lambda t: soft_onset(t, 0.004) * math.exp(-t / decay), (1.0, 0.22)), 0.0, 1.0)
    if down:
        overlay(out, tone(lambda t: 165.0, 0.06, lambda t: soft_onset(t, 0.004) * math.exp(-t / 0.03)), 0.0, 0.4)
    return one_shot(mellow(out, 4500.0), 4.0)


def purchase() -> list[float]:
    """A happy four-note arpeggio, C E G C, the last note ringing out."""
    out = silence(1.4)
    for n, (f, d) in enumerate(((523.25, 0.14), (659.25, 0.14), (783.99, 0.16), (1046.5, 0.28))):
        overlay(out, note(f, d * 1.5 if n == 3 else d, 1.25), n * 0.055, 0.8 + 0.07 * n)
    return fade_out(mellow(out, 5000.0), 0.3)


def placed() -> list[float]:
    """A satisfying soft click into place, then a small water-drop glow."""
    lead = 0.006                                 # a little true silence first, so no device or trim clips the click
    out = silence(0.6)
    knock = tone(lambda t: 330.0 * (1.0 - 0.15 * min(t / 0.06, 1.0)), 0.06,
                 lambda t: soft_onset(t, 0.0012) * math.exp(-t / 0.014), (1.0, 0.3))
    overlay(out, knock, lead, 1.1)
    overlay(out, droplet(600.0, 900.0, 0.07, 0.16), lead + 0.045, 0.7)
    overlay(out, note(1046.5, 0.2, 0.4, (1.0, 0.0, 0.1)), lead + 0.06, 0.35)
    click, bp = noise(0.008, 311), Biquad("bp", 1800, 2.0)
    overlay(out, [bp(x) * math.exp(-i / RATE / 0.0012) for i, x in enumerate(click)], lead, 0.3)
    return mellow(fade_out(out, 0.15), 5000.0)


def bird_phrases() -> list[list[tuple]]:
    """The garden songbird the owner chose (preview 03a): three short whistled
    phrases and a faint second bird's "tsip" triple, as notes
    (at, f0, f1, dur, trill, gain) from the start of each phrase. The seeded
    draws run in 03a's order, so every note is 03a's own."""
    rng, phrases = random.Random(31), []
    for _ in range(3):
        notes, t = [], 0.0
        for _ in range(rng.randint(4, 6)):
            dur = rng.uniform(0.06, 0.13)
            f0 = rng.uniform(2700, 4000)
            f1 = f0 * rng.choice((0.8, 0.9, 1.15, 1.25))
            trill = rng.choice((0.0, 0.0, 38.0))
            notes.append((t, f0, f1, dur, trill, rng.uniform(0.6, 1.0)))
            t += dur + rng.uniform(0.03, 0.07)
        phrases.append(notes)
    phrases.append([(k * 0.09, 5200.0, 4300.0, 0.035, 0.0, 0.25) for k in range(3)])
    return phrases


def bird_call(phrase: int) -> list[float]:
    """One call of the Home birds, alone: the soundscape spaces the calls out
    and picks which one sings (game/services/sound_cues.gd CALLS). Softer than
    03a's loop: a -7 dB shelf above 3 kHz takes the edge off the whistles and
    the far bird's high "tsip", and 12 ms fades start and end it at zero."""
    notes = bird_phrases()[phrase]
    lead, tail = 0.012, 0.16

    def note(f0: float, f1: float, dur: float, trill: float) -> list[float]:
        return tone(lambda t: f0 + (f1 - f0) * (t / dur) + (150 * math.sin(2 * math.pi * trill * t) if trill else 0.0),
                    dur, lambda t: math.sin(math.pi * min(t / dur, 1.0)) ** 1.5, (1.0, 0.08))

    out = silence(lead + max(at + dur for at, _f0, _f1, dur, _tr, _g in notes) + tail)
    for at, f0, f1, dur, trill, gain in notes:
        overlay(out, note(f0, f1, dur, trill), lead + at, gain)
    # Distance: soften the top and add two faint ground reflections.
    lp, shelf = Biquad("lp", 6500), Biquad("hs", 3000, 0.6, -7.0)
    dry = [shelf(lp(s)) for s in out]
    wet = dry[:]
    for delay, gain in ((0.031, 0.22), (0.067, 0.12)):
        d = int(delay * RATE)
        for i in range(d, len(wet)):
            wet[i] += gain * dry[i - d]
    return one_shot(wet, 12.0)


# Loudness match to the clip each one replaced, fitted to the chosen prepped renders.
G_PAD_DOWN, G_PAD_UP, G_PURCHASE, G_PLACED = 0.867976, 0.416726, 0.218323, 0.245039

# ---- ability cues (Sleep, Swap, Throw, Lifesaver, wardrobe) --------------------
def arp(freqs, gap: float, decay: float, tail: float, harm=(1.0, 0.12, 0.04), gains=None, cutoff: float = 5500.0) -> list[float]:
    """Soft notes one after another (gap seconds apart), each ringing for its decay; the last rings `tail` longer."""
    total = gap * (len(freqs) - 1) + decay * 4 + tail
    out = silence(total)
    for n, f in enumerate(freqs):
        g = gains[n] if gains else 1.0 - 0.06 * n
        overlay(out, note(f, decay * (1.4 if n == len(freqs) - 1 else 1.0), total, harm), n * gap, g)
    return mellow(fade_out(out, min(0.2, total / 3)), cutoff)


def ability_doze() -> list[float]:
    """Sleep: a pip nodding off, three soft notes drifting down G E C."""
    return one_shot(arp((783.99, 659.25, 523.25), 0.16, 0.1, 0.08, (1.0, 0.1), (1.0, 0.85, 0.7), 4500.0))


def swap_sparkle() -> list[float]:
    """Swap: glints rising where the pip leaves, then a softer, falling answer where it arrives."""
    out = silence(0.66)
    for n, f in enumerate((1046.5, 1318.51, 1567.98)):
        overlay(out, note(f, 0.07, 0.4, (1.0, 0.0, 0.12)), n * 0.045, 0.9 - 0.1 * n)
    for n, f in enumerate((1567.98, 1318.51, 1046.5)):
        overlay(out, note(f, 0.09, 0.45, (1.0, 0.0, 0.1)), 0.25 + n * 0.05, 0.7 - 0.08 * n)
    return one_shot(mellow(fade_out(out, 0.15), 5500.0))


def throw_charge() -> list[float]:
    """Throw: one soft blip of the power's rise; the game plays it higher as the power climbs."""
    return one_shot(mellow(note(587.33, 0.028, 0.14, (1.0, 0.15, 0.0)), 4500.0), 3.0)


def throw_aim() -> list[float]:
    """Throw: a quiet airy swish as the aim marker turns round at the cone's edge."""
    src, bp, lp = noise(0.2, 913), Biquad("bp", 700, 1.2), Biquad("lp", 1800)
    out = []
    for i, x in enumerate(src):
        u = i / len(src)
        bp.set(600 + 700 * math.sin(math.pi * u))
        out.append(math.sin(math.pi * u) ** 2 * (bp(x) + 0.5 * lp(x)))
    return one_shot(out, 8.0)


def lifesaver_pop() -> list[float]:
    """Lifesaver: a bouncy boing up and a second, smaller one, then three glints: saved."""
    out = silence(0.58)
    overlay(out, droplet(330.0, 880.0, 0.11, 0.07, (1.0, 0.18)), 0.0, 1.0)
    overlay(out, droplet(440.0, 1100.0, 0.09, 0.06, (1.0, 0.15)), 0.12, 0.75)
    for n, f in enumerate((1046.5, 1318.51, 1567.98)):
        overlay(out, note(f, 0.08, 0.4, (1.0, 0.0, 0.1)), 0.24 + n * 0.05, 0.6 - 0.08 * n)
    return one_shot(mellow(fade_out(out, 0.2), 5500.0))


def ability_equip() -> list[float]:
    """Wardrobe: an ability put on, two quick rising notes G C."""
    return one_shot(arp((783.99, 1046.5), 0.06, 0.085, 0.06))


def ability_up_2() -> list[float]:
    """Wardrobe: level 2, a brighter run up E G C."""
    return one_shot(arp((659.25, 783.99, 1046.5), 0.05, 0.09, 0.1))


def ability_up_3() -> list[float]:
    """Wardrobe: level 3, the same run a step higher with a fourth note and a glint on top."""
    out = arp((783.99, 987.77, 1318.51, 1567.98), 0.05, 0.1, 0.2, gains=(0.9, 0.95, 1.0, 1.0))
    overlay(out, note(2093.0, 0.09, 0.4, (1.0, 0.0, 0.08)), 0.17, 0.35)
    return one_shot(mellow(fade_out(out, 0.2), 6000.0))


# ---- footsteps and hops by surface --------------------------------------------
# One foot contact or one hop landing per take, a few takes a surface so a walk
# never repeats one sound. Cute and soft: rounded knocks and puffs, nothing sharp.
def shaped_noise(seconds: float, seed: int, cutoff: float, attack: float, decay: float) -> list[float]:
    """A soft puff of low-passed noise: a slow attack, an exponential decay."""
    lp = Biquad("lp", cutoff)
    return [lp(x) * soft_onset(i / RATE, attack) * math.exp(-i / RATE / decay) for i, x in enumerate(noise(seconds, seed))]


def step_wood(take: int) -> list[float]:
    """A hollow wooden knock under a small foot, a little different each take."""
    f = (205.0, 238.0, 188.0, 222.0)[take]
    out = silence(0.1)
    overlay(out, thunk(f, 0.08, 0.02 + 0.002 * take), 0.0, 1.0)
    overlay(out, shaped_noise(0.05, 300 + take, 1500.0, 0.004, 0.01), 0.0, 0.35)
    return one_shot(mellow(out, 3600.0))


def step_stone(take: int) -> list[float]:
    """A small round tap on stone: higher and drier than wood, with a faint ring."""
    f = (540.0, 610.0, 500.0, 575.0)[take]
    out = silence(0.095)
    overlay(out, note(f, 0.014 + 0.001 * take, 0.08, (1.0, 0.12, 0.0)), 0.0, 1.0)
    overlay(out, note(f * 2.4, 0.008, 0.04, (1.0,)), 0.0, 0.12)
    overlay(out, shaped_noise(0.03, 320 + take, 2200.0, 0.003, 0.006), 0.0, 0.25)
    return one_shot(mellow(out, 4200.0))


def step_grass(take: int) -> list[float]:
    """A soft rustle of grass with a muffled thud under it."""
    out = silence(0.1)
    overlay(out, shaped_noise(0.1, 340 + take, 1700.0 + 150 * take, 0.012, 0.032), 0.0, 1.0)
    overlay(out, thunk((118.0, 132.0, 108.0, 124.0)[take], 0.06, 0.016), 0.0, 0.7)
    return one_shot(mellow(out, 3000.0), 6.0)


def step_sand(take: int) -> list[float]:
    """A muted, sandy scuff: low noise swelling in softly, a faint thud under it."""
    out = silence(0.108)
    overlay(out, shaped_noise(0.108, 360 + take, 1050.0 + 120 * take, 0.02, 0.04), 0.0, 1.0)
    overlay(out, thunk((96.0, 108.0, 88.0, 102.0)[take], 0.07, 0.02), 0.0, 0.6)
    return one_shot(mellow(out, 2400.0), 8.0)


def hop_stone(take: int) -> list[float]:
    """A little boop on stone: a rounded blip that lifts a touch, over a tiny tap."""
    f = (560.0, 640.0)[take]
    out = silence(0.13)
    overlay(out, droplet(f, f * 1.25, 0.06, 0.04), 0.0, 1.0)
    overlay(out, note(f * 2.0, 0.012, 0.04, (1.0,)), 0.0, 0.18)
    return one_shot(mellow(out, 4500.0))


def hop_log(take: int) -> list[float]:
    """A hollow wooden boop for a log: lower, rounder, a quick knock under it."""
    f = (330.0, 372.0)[take]
    out = silence(0.15)
    overlay(out, droplet(f, f * 1.18, 0.07, 0.05, (1.0, 0.25)), 0.0, 1.0)
    overlay(out, thunk(f * 0.62, 0.06, 0.018), 0.0, 0.5)
    return one_shot(mellow(out, 3600.0))


def hop_wood(take: int) -> list[float]:
    """A springy plank boop: a small knock, then a short rising blip."""
    f = (430.0, 486.0)[take]
    out = silence(0.14)
    overlay(out, thunk(f * 0.55, 0.06, 0.016), 0.0, 0.7)
    overlay(out, droplet(f, f * 1.2, 0.06, 0.035, (1.0, 0.15)), 0.008, 0.9)
    return one_shot(mellow(out, 3800.0))


def hop_grass(take: int) -> list[float]:
    """A soft puff and a muffled boop for a landing on grass."""
    f = (300.0, 340.0)[take]
    out = silence(0.14)
    overlay(out, droplet(f, f * 1.15, 0.07, 0.04, (1.0, 0.08)), 0.0, 0.8)
    overlay(out, shaped_noise(0.1, 380 + take, 1500.0, 0.012, 0.03), 0.0, 0.7)
    return one_shot(mellow(out, 3000.0), 6.0)


def hop_sand(take: int) -> list[float]:
    """A dull, sandy flump with a small low boop."""
    f = (230.0, 262.0)[take]
    out = silence(0.15)
    overlay(out, droplet(f, f * 1.1, 0.08, 0.05, (1.0, 0.05)), 0.0, 0.8)
    overlay(out, shaped_noise(0.13, 400 + take, 1000.0, 0.02, 0.04), 0.0, 0.8)
    return one_shot(mellow(out, 2400.0), 8.0)


# Surface -> (recipe, takes). A step on no known ground keeps the original footstep-1 and -2 clips.
STEP_RECIPES = {"wood": (step_wood, 4), "stone": (step_stone, 4), "grass": (step_grass, 4), "sand": (step_sand, 4)}
HOP_RECIPES = {"stone": hop_stone, "log": hop_log, "wood": hop_wood, "grass": hop_grass, "sand": hop_sand}


def surface_cues() -> dict:
    found = {}
    for surface, (recipe, takes) in STEP_RECIPES.items():
        for take in range(takes):
            found[f"step-{surface}-{take + 1}"] = lambda r=recipe, t=take: r(t)
    for kind, recipe in HOP_RECIPES.items():
        for take in range(2):
            found[f"hop-{kind}-{take + 1}"] = lambda r=recipe, t=take: r(t)
    return found


# Recipes whose level was matched to the clip they replaced, so not peak-normalised.
MATCHED = ("pad-down", "pad-up", "purchase", "placed")

# File name (in game/assets/audio) -> recipe. Keep in step with sound_cues.gd.
CUES = {
    "bell": bell,
    "pop": pop,
    "water-surge": water_surge,
    "birds-1": lambda: bird_call(0),
    "birds-2": lambda: bird_call(1),
    "birds-3": lambda: bird_call(2),
    "birds-far": lambda: bird_call(3),
    "tick": tick,
    "sparkle": sparkle,
    "pad-down": lambda: louder(pad_press(True), G_PAD_DOWN),
    "pad-up": lambda: louder(pad_press(False), G_PAD_UP),
    "purchase": lambda: louder(purchase(), G_PURCHASE),
    "placed": lambda: louder(placed(), G_PLACED),
    "ability-doze": ability_doze,
    "swap-sparkle": swap_sparkle,
    "throw-charge": throw_charge,
    "throw-aim": throw_aim,
    "lifesaver-pop": lifesaver_pop,
    "ability-equip": ability_equip,
    "ability-up-2": ability_up_2,
    "ability-up-3": ability_up_3,
    **surface_cues(),
}
APPROVED = {
    "bell": "5c538dd5a486f328eb493e6d36d1c8be6b4ed46b6ffdb54881fd2b8d62184f32",
    "pop": "739a5feaed982e9c3ab5e94ce5f85d311197e8ed7dfdfcd3aa107d957c0bb502",
    "water-surge": "285300afaef13c4f5b5c0fea874894f09db4beee577c897007fb95de6ad18138",
    "birds-1": "81d1f24f084dd1790968eed93f0abd911b8556d6427ec6c1f77b9dc9fde6d143",
    "birds-2": "5ef55ebcc385d8cd192de5ca1a96c31ac1f690300fbdf5575e629f23044ca512",
    "birds-3": "f274b882c39be16a966323a42cb34e13b233f23a74758af78ab2d50120208b8e",
    "birds-far": "89632db35b3ff1dd685912bbd7c47ae8c8d39af44a3437abeef4ea1f1014f44b",
    "tick": "349de2096de8ce965ac139effddc5e90430af17e51e017bc7b0fcb8686d7ffa1",
    "sparkle": "b87bbf727ea49ea4b309b1f7ca0f01d8aff2edc2c52d4a8b5628c48d765b9b01",
    "pad-down": "8a34fc5f9ca89086bc9078912fa7c231e603e76db6a8bd94c714c64d67bacba0",
    "pad-up": "0526b0b214d442d7d3ddfa0fcf89cc3c5202d5fcf1f210a25d728f9f06defa36",
    "purchase": "d8fd633c0c4a1146b025b3e8d2a143a1564c54ba3a052be908f6ddf87f62ef14",
    "placed": "bb1826b2d46a75c888f9669edb12925f1c1481d7a628271f5ef11560963f6819",
    "ability-doze": "8af905d4358997d2741ca85475c570c768d4202b64077e6051612d4feaa28ef3",
    "swap-sparkle": "20905c39f4a30784b8e8adea4202a86648eec94c7b311847578f971b4c6a2726",
    "throw-charge": "af1f842e88ba44b6fb0a626c89c0b9e7ff67baa0fb88e906dae5c1f627db5289",
    "throw-aim": "96ea1cf7ed60a2fc38f98f2f8ea6c8d72374d7271b249909f96824ca8d0bc628",
    "lifesaver-pop": "b6ecfc908e198ee1428501f04c13faecb777e8b92796468ad5c3a02beb7aeb8b",
    "ability-equip": "39ff6cd79c1464531d38102df481db161a92deb91840654d0ebe4d41f9c04a5b",
    "ability-up-2": "671b5b08aa8ef1af8bf9a269b47e0094feadcd41bfa227fe33c80506c60d2f99",
    "ability-up-3": "5fda0c86214e9bf8949884f50418d1ea889ecfbc95a1d7ab1c5a78c77d5f228d",
    "step-wood-1": "2c35a65f84b268da4602813b9ad6eb3d01910dda94d710c559776b6182260bba",
    "step-wood-2": "c90de0c2cf9b171526ddb4c93e7a0ae7b79cb8f97d4559eb7f66acb012ed4f58",
    "step-wood-3": "1153017d1d174dbcf04234f5e389048f0f06ca7e024c1761ab0d7896729e2bbe",
    "step-wood-4": "89fb75f231984513589cd14bca98b299faeb18a21897061285f81bc858cc146f",
    "step-stone-1": "0a22b3eb336ad358237d57d7b654b1e8509338f6c7ce0723042e82c6aa00ec4c",
    "step-stone-2": "085e0d48a9bf9145559d0b4c1371c360931b1236e827326e8f034cda3ea4ac7a",
    "step-stone-3": "17f159ec970046dedc801bad4a223772b84e7051f6153923b4429adde7046a91",
    "step-stone-4": "422c9134a6aa58963834d91976bbe4f088af1cad30621bc641ffff52aee73daa",
    "step-grass-1": "b07faea981b3ec3cbdb1a01ca8b4b7e1e0e88ec1845772ac7688109cacd0854b",
    "step-grass-2": "6bea914509e38f1d7358e6a53453f128d178bb85aa4c2994bf0a8bf8abf417c8",
    "step-grass-3": "c2e13a9f67107285c95105ab969dc1bf1d1dcd808117812e15efed55a92442fc",
    "step-grass-4": "82f676dfe492493508e55f217f83694673ac76a2de84e3021bc778ff1946edc0",
    "step-sand-1": "00e7788f140899c4ba9defab298cc3a166093ea057093723d9499c4e55d22994",
    "step-sand-2": "4834caf96024147e113c23c8ea93ef8a58254f0d848ce8568658ceeb194c1721",
    "step-sand-3": "2195bf4f47dbf8e4a317e17aa52507889ce2a74a8b69da57f1936895edc6dc68",
    "step-sand-4": "0749b457c1505cad59fb68f7c9be8a887c163015ebba0886b0d5f04c0faa3967",
    "hop-stone-1": "4e711093c49738ed6b5db8c6a1726692d273aea51eea8ff0e84fab4409b8cea7",
    "hop-stone-2": "daee109d07a5cc47ed5681de0b129913482af4ea92a844d7140994ad474d0bf6",
    "hop-log-1": "e1e5d405b099f50504f8255448f7061577d2b2d0da83c65bbea66623679f6c47",
    "hop-log-2": "2b450a4c83636f3be94ac6f6d2adf8b01cb4638598d6b8f01b1ce675450d2b33",
    "hop-wood-1": "359763fe4297a0b85c4f1df850b2169689012948f931c86e830b6db9deb47a31",
    "hop-wood-2": "011beaf2cf7180dd7a95b86086d5574a97e1c6b7bfa6409df5c52f231340a8df",
    "hop-grass-1": "eed7b41075298b6b1e7c4802d590933a9616ec7347e30e6fdd6fbf8962cedf9c",
    "hop-grass-2": "e69925a50af511b733e30c95e962e1e398975665a65556dc32d7d69446034e6d",
    "hop-sand-1": "0b6b054bcfcef833e015e7eeae742a4006db7af992409548649d56c50c7c4a8c",
    "hop-sand-2": "ea48464008cd999ae2b83f8aed6c5b5b0aad7e26b4063a543eac79f35402d1ec",
}


def encode(samples: list[float]) -> bytes:
    if max(abs(s) for s in samples) >= 1.0:
        raise ValueError("Clipped PCM")
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as clip:
        clip.setnchannels(1)
        clip.setsampwidth(2)
        clip.setframerate(RATE)
        clip.writeframes(struct.pack(f"<{len(samples)}h", *(round(s * 32767) for s in samples)))
    return buffer.getvalue()


def render(name: str) -> bytes:
    return encode(CUES[name]())


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", choices=sorted(CUES), action="append", help="render only these cues")
    parser.add_argument("--accept", action="store_true", help="write even if the hash differs from APPROVED")
    parser.add_argument("--output-dir", type=Path, default=OUT)
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    drift = []
    for name in args.only or CUES:
        data = render(name)
        digest = hashlib.sha256(data).hexdigest()
        if digest != APPROVED.get(name) and not args.accept:
            drift.append(f"    \"{name}\": \"{digest}\",")
            continue
        (args.output_dir / f"{name}.wav").write_bytes(data)
        print(f"Wrote {name}.wav {digest}")
    if drift:
        raise SystemExit("These cues differ from their approved hashes; nothing was written for them.\n"
                         "Listen with --accept, then update APPROVED:\n" + "\n".join(drift))


if __name__ == "__main__":
    main()
