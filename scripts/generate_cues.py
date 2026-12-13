"""Generate After You's synthesised world cues: bell, pop, bird calls and the
quiet UI confirmations (a toggle's tick, Pollen's sparkle, a purchase), the pad
press and release and the placed click. The other sounds, including the hop landings, are ElevenLabs takes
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

# ---- musical moments: the After You motif and the flourishes built on it -------------
# All three are written in C and the game transposes them to the level's key by pitch
# (sound_cues.gd FLOURISH_KEY_SHIFT). The motif is G4 C5 E5: "af-ter you", sol do mi,
# two short notes then the held one. agent-docs/AUDIO.md, Motif.
MOTIF = (392.00, 523.25, 659.25)
MOTIF_GAP = 0.2
G_FLOURISH = 0.78                                # RMS about that of bloom.wav, peak under purchase.wav


def kalimba(f: float, decay: float, dur: float) -> list[float]:
    """A soft kalimba or marimba note: a round body, a short woody partial, a slow-ish 5 ms onset."""
    body = tone(lambda t: f, dur, lambda t: soft_onset(t, 0.005) * math.exp(-t / decay), (1.0, 0.0, 0.07))
    wood = tone(lambda t: f * 4.0, dur, lambda t: soft_onset(t, 0.004) * math.exp(-t / 0.05), (0.09,))
    return [a + b for a, b in zip(body, wood)]


def motif_notes(out: list[float], at: float = 0.0, gain: float = 1.0, last_decay: float = 0.55) -> None:
    for n, f in enumerate(MOTIF):
        last = n == len(MOTIF) - 1
        overlay(out, kalimba(f, last_decay if last else 0.28, 1.6), at + n * MOTIF_GAP, gain * (0.9 + 0.1 * n))


def flourish_finish(out: list[float], seconds: float) -> list[float]:
    out = out[:int(seconds * RATE)]
    return one_shot(mellow(fade_out(out, 0.35), 4800.0), 4.0)


def flourish_stage() -> list[float]:
    """A stage finished: the motif, then a high G with the C under it, settling."""
    out = silence(2.0)
    motif_notes(out, last_decay=0.35)
    overlay(out, kalimba(783.99, 0.6, 1.4), 0.72, 0.8)
    overlay(out, kalimba(523.25, 0.7, 1.4), 0.72, 0.45)
    return louder(flourish_finish(out, 1.9), G_FLOURISH * 1.12)


def flourish_keepsake() -> list[float]:
    """A keepsake earned: the motif, a small twinkle climbing C major, then C and G ringing together."""
    out = silence(2.6)
    motif_notes(out, last_decay=0.3)
    for n, f in enumerate((783.99, 880.0, 1046.5)):
        overlay(out, kalimba(f, 0.22, 0.9), 0.7 + 0.13 * n, 0.62)
    overlay(out, kalimba(1046.5, 0.7, 1.6), 1.12, 0.7)
    overlay(out, kalimba(783.99, 0.8, 1.6), 1.12, 0.5)
    overlay(out, kalimba(523.25, 0.9, 1.6), 1.12, 0.45)
    return louder(flourish_finish(out, 2.4), G_FLOURISH)


def flourish_chapter() -> list[float]:
    """A level finished: the motif, a low C under a rolled C major chord, a last glint, then a long warm ring."""
    out = silence(3.0)
    motif_notes(out, last_decay=0.3)
    overlay(out, kalimba(261.63, 1.1, 2.0), 0.7, 0.7)
    for n, f in enumerate((523.25, 659.25, 783.99, 1046.5)):
        overlay(out, kalimba(f, 0.9 if n < 3 else 1.1, 2.0), 0.7 + 0.07 * n, 0.55 + 0.05 * n)
    overlay(out, kalimba(1318.5, 0.3, 1.0), 1.45, 0.4)
    overlay(out, kalimba(1046.5, 0.9, 1.4), 1.6, 0.55)
    overlay(out, kalimba(783.99, 1.0, 1.4), 1.6, 0.4)
    return louder(flourish_finish(out, 2.5), G_FLOURISH * 1.3)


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


def cascade(samples: list[float], *stages: tuple[str, float]) -> list[float]:
    """Runs the samples through filters in turn, e.g. cascade(x, ("lp", 1000), ("lp", 1000)) for a steeper low-pass."""
    filters = [Biquad(kind, freq) for kind, freq in stages]
    out = []
    for x in samples:
        for f in filters:
            x = f(x)
        out.append(x)
    return out


def pat(f0: float, f1: float, seconds: float, decay: float, onset: float = 0.003, harmonics=(1.0,)) -> list[float]:
    """A soft rounded knock: a sine gliding f0 to f1, a slow onset, a short decay."""
    return tone(lambda t: f0 + (f1 - f0) * min(t / seconds, 1.0), seconds,
                lambda t: soft_onset(t, onset) * math.exp(-t / decay), harmonics)


def breath(seconds: float, seed: int, low: float, high: float, attack: float, decay: float) -> list[float]:
    """A muffled puff of noise: high-passed at `low`, low-passed twice at `high` so nothing hisses."""
    return [x * soft_onset(i / RATE, attack) * math.exp(-i / RATE / decay)
            for i, x in enumerate(cascade(noise(seconds, seed), ("lp", high), ("lp", high), ("hp", low)))]


def soft_finish(samples: list[float], top: float) -> list[float]:
    return one_shot(cascade(samples, ("lp", top), ("lp", top)), 8.0)


def step(surface: str, take: int) -> list[float]:
    """One foot. Wood and stone: a soft low thump with a whisper of noise. Grass: a plush pat, a round
    330 Hz knock with a faint low leaf, like a paw on a cushion. Sand: a muffled puff with a small pat
    under it. Nothing above 2 kHz on grass or sand (hiss reads loud and harsh), no low box thump."""
    f = (1.0, 1.1, 0.92, 1.05)[take]
    out = silence(0.1)
    if surface in ("grass", "sand"):
        f = (1.0, 1.06, 0.97, 1.03)[take]   # takes close in pitch, so close in weight above 300 Hz
    if surface == "grass":
        overlay(out, pat(330.0 * f, 264.0 * f, 0.05, 0.016, 0.003, (1.0, 0.12)), 0.0, 1.0)
        overlay(out, breath(0.08, 600 + take, 250.0, 1000.0, 0.012, 0.02), 0.0, 0.1)
        return soft_finish(out, 2000.0)
    if surface == "sand":
        overlay(out, pat(300.0 * f, 240.0 * f, 0.04, 0.012), 0.0, 0.5)
        overlay(out, breath(0.09, 856 + take, 200.0, 1300.0, 0.014, 0.03), 0.0, 1.0)
        return soft_finish(out, 1700.0)
    # thump pitch, puff cutoff, puff level, puff decay, output low-pass
    pitch, cut, level, decay, top = {"wood": (260.0, 2400.0, 0.5, 0.025, 3200.0), "stone": (300.0, 900.0, 0.15, 0.03, 1800.0)}[surface]
    overlay(out, thunk(pitch * f, 0.08, 0.022), 0.0, 1.0)
    overlay(out, shaped_noise(0.09, 600 + take, cut, 0.02, decay), 0.0, level)
    return one_shot(mellow(out, top), 8.0)


def hop(surface: str, take: int) -> list[float]:
    """A hop landing on grass or sand: the step's own pat a touch heavier and longer, then a small settle
    pat. The two takes differ a little in pitch."""
    f = (1.0, 1.08)[take]
    out = silence(0.15)
    if surface == "grass":
        overlay(out, pat(270.0 * f, 202.5 * f, 0.07, 0.026, 0.004, (1.0, 0.1)), 0.0, 1.0)
        overlay(out, pat(337.5 * f, 270.0 * f, 0.04, 0.012), 0.06, 0.4)
        overlay(out, breath(0.1, 700 + take, 250.0, 1000.0, 0.014, 0.03), 0.0, 0.1)
        return soft_finish(out, 2000.0)
    overlay(out, pat(230.0 * f, 172.5 * f, 0.06, 0.018, 0.004), 0.0, 0.5)
    overlay(out, breath(0.1, 900 + take, 200.0, 1300.0, 0.016, 0.04), 0.0, 1.0)
    overlay(out, breath(0.07, 910 + take, 200.0, 1100.0, 0.01, 0.025), 0.06, 0.5)
    return soft_finish(out, 1700.0)


# Surface -> takes. A step on no known ground keeps the original footstep-1 and -2 clips. The stone, log
# and wood hop landings are ElevenLabs recordings shipped as WAV files (hop-<kind>-1/2.wav); the grass
# and sand ones are these recipes, soft and dark (see step and hop).
STEP_SURFACES = ("wood", "stone", "grass", "sand")
HOP_SURFACES = ("grass", "sand")


def surface_cues() -> dict:
    return {f"step-{surface}-{take + 1}": (lambda sf=surface, t=take: step(sf, t))
            for surface in STEP_SURFACES for take in range(4)} | {
        f"hop-{surface}-{take + 1}": (lambda sf=surface, t=take: hop(sf, t))
        for surface in HOP_SURFACES for take in range(2)}


# ---- the Fog Marsh fuelling (content/endings/fog_marsh.gd) -------------------------
def fuel_glug() -> list[float]:
    """A soft burble: six round blips that glide up a little, close together and none alike, like bubbles
    rising through thick fluid. Low and rounded, nothing sharp."""
    out = silence(1.05)
    for at, f0, f1, dur in ((0.0, 260.0, 420.0, 0.11), (0.16, 300.0, 480.0, 0.10), (0.34, 240.0, 380.0, 0.12),
                            (0.50, 330.0, 520.0, 0.09), (0.66, 280.0, 440.0, 0.11), (0.86, 250.0, 400.0, 0.10)):
        overlay(out, droplet(f0, f1, dur, dur * 0.55), at, 0.7)
    return one_shot(mellow(out, 3500.0))


def fuel_puff() -> list[float]:
    """A tiny soft puff off a lid: a muffled breath of noise over a small low pat."""
    out = silence(0.16)
    overlay(out, pat(220.0, 170.0, 0.05, 0.016), 0.0, 0.5)
    overlay(out, breath(0.14, 1301, 250.0, 1100.0, 0.012, 0.035), 0.0, 1.0)
    return soft_finish(out, 1800.0)


# Recipes whose level was matched to the clip they replaced, so not peak-normalised.
MATCHED = ("pad-down", "pad-up", "purchase", "placed", "flourish-stage", "flourish-keepsake", "flourish-chapter")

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
    "flourish-stage": flourish_stage,
    "flourish-keepsake": flourish_keepsake,
    "flourish-chapter": flourish_chapter,
    "fuel-glug": fuel_glug,
    "fuel-puff": fuel_puff,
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
    "hop-grass-1": "caeedddc31dfa497d6c50d6f7d4a01220c46a3de85e7eaf56ff1bd6dede8e419",
    "hop-grass-2": "a83a94b9ece5ab717272c7bc128a8d992f558fc15c71e587fab8d51466ad8f75",
    "hop-sand-1": "f874e085e9f87280c7ec9aa4f2a80db5d96aaa9b033d6488bd8a3032b216fd5c",
    "hop-sand-2": "f1abbffb172170eda2f02b884acf6674398bbc4cb6e7aaf7ed3ecbae1da5d0f3",
    "flourish-stage": "023d123e377164f6dbe82eeaf0d41f8e01cf0c2f71439da51ab41f1586626f35",
    "flourish-keepsake": "1005fef028b4540015839be1161849845c3fe51b62a1b99ebe8c361cce640b5b",
    "flourish-chapter": "348527b8236f7a9d03592f68bfcea4cea58078a28a4738b9b2e4a57ad30695ca",
    "fuel-glug": "ccd555f164ffccc1fcb43f49ec6be2c04d9be7addd7d1cef2e74a88d149b7a22",
    "fuel-puff": "62003357de97f0c6d190bcd1ed61eb012b9bb7726c63bcd6f4b82bd4b88581b9",
    "step-wood-1": "1e97cad1c749ec3e2f94db73f104636efe333c308ab8a3b291b79b22cc033a95",
    "step-wood-2": "bf700146818ac38c9242433a3fd281064ab2487b4210ea1261d6d8c138df78a1",
    "step-wood-3": "69dad873f43b62c20bee5df2149efb79c1406888ff65370a70285d0abbcaba9a",
    "step-wood-4": "4114c658edcf7e99010273f7e37e89b3fb2afe7b4ddae371a311785a0f2e15cf",
    "step-stone-1": "56cc373ffa3984e653240c53bb42ecc019e91406a77f3500b9469ad1bc2cc443",
    "step-stone-2": "f4609fa5ff742bb2e55ccdd03682b1b2aef29ad15216d351c44a18167ff142bc",
    "step-stone-3": "db9d6e830635a2411a9854725e90c9d38f8425b4b00176ce8c3e88d57c05751b",
    "step-stone-4": "f29e8d79918100c9a978e7bf0a05689d780a6647fdcea965668dfa00fa6074b1",
    "step-grass-1": "52ee90819da8dbfd751a5f8da08f626ee4529ca9435cf0e7af4fd6a5f5226109",
    "step-grass-2": "3aa18175ebbf18839000f238cc59d8a884abe9c52a0c0f888fe33e91cd9d9084",
    "step-grass-3": "81e2598ecf626340b32001bc009500c5688a9ea0e04ca331293aa6cce239b874",
    "step-grass-4": "604381ba01f48e8751f8fa370e95a006a226efbbc819546b2a18d0b65b6ec29b",
    "step-sand-1": "dc6ee00050bda16ef88c2564e76f121173598f2c43c600a1f272319972a7bf3a",
    "step-sand-2": "0b1fc9b9eefd94f3d3b24642c1032bafcaba779e1a640f4f803c59617b99d8f8",
    "step-sand-3": "10cb382a305c92cbdeb7f09962ac5b22ff36c86f501c86f31a038ba7d505e458",
    "step-sand-4": "febb0619c9690081cc88b6f6b2bcd65eb2c9c4978748e3cb1f8a0c83ade69269",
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
