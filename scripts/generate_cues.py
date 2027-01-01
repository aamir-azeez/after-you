"""Generate After You's synthesised world cues: bell, pop, bird calls and the
quiet UI confirmations (a toggle's tick, Pollen's sparkle, a purchase), the pad
press and release and the placed click. The other sounds, including the hop landings and most ability sounds, are ElevenLabs takes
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
from functools import partial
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


def release(samples: list[float], at: int, count: int) -> None:
    """A cosine fade to zero over samples[at:at+count], in place."""
    for j in range(count):
        samples[at + j] *= 0.5 * (1.0 + math.cos(math.pi * (j + 1) / (count + 1)))


def tone(freq_at, seconds: float, env, harmonics=(1.0,)) -> list[float]:
    """Phase-integrated tone: freq_at(t) in Hz, env(t) amplitude. A harmonic that would pass
    0.45 * RATE anywhere in the note is dropped for the whole note (it would fold back as buzz),
    and a note still ringing at its end gets a short cosine release instead of a click."""
    count = int(seconds * RATE)
    freqs = [freq_at(i / RATE) for i in range(count)]
    envs = [env(i / RATE) for i in range(count)]
    top = max(freqs, default=0.0)
    keep = [(k + 1, h) for k, h in enumerate(harmonics) if h and (k + 1) * top <= 0.45 * RATE]
    out, phase = [], 0.0
    for i in range(count):
        phase += 2 * math.pi * freqs[i] / RATE
        out.append(envs[i] * sum(h * math.sin(n * phase) for n, h in keep))
    if count:
        peak = max(abs(e) for e in envs)
        if abs(envs[-1]) > 0.01 * peak:
            n = min(int(0.015 * RATE), count // 4)
            release(out, count - n, n)
    return out


def overlay(dest: list[float], src: list[float], at: float, gain: float = 1.0) -> None:
    start = int(at * RATE)
    room = len(dest) - start
    if 0 < room < len(src) and start >= 0:
        peak = max((abs(x) for x in src), default=0.0)
        if max((abs(x) for x in src[room:]), default=0.0) > 0.01 * peak:
            src = list(src)
            release(src, room - min(int(0.015 * RATE), room // 4), min(int(0.015 * RATE), room // 4))
            src = src[:room]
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


def purchase() -> list[float]:
    """A happy four-note arpeggio, C E G C, the last note ringing out."""
    out = silence(1.4)
    for n, (f, d) in enumerate(((523.25, 0.14), (659.25, 0.14), (783.99, 0.16), (1046.5, 0.28))):
        overlay(out, note(f, d * 1.5 if n == 3 else d, 1.25), n * 0.055, 0.8 + 0.07 * n)
    return fade_out(mellow(out, 5000.0), 0.3)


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
G_AWARD = 1.265                                  # peak -8 dB, loudness of purchase.wav like the kalimba take picked
G_PURCHASE = 0.218323

# ---- musical moments: the After You motif and the flourishes built on it -------------
# All three are written in C and the game transposes them to the level's key by pitch
# (sound_cues.gd FLOURISH_KEY_SHIFT). The motif is G4 C5 E5: "af-ter you", sol do mi,
# two short notes then the held one. agent-docs/AUDIO.md, Motif.
MOTIF = (392.00, 523.25, 659.25)
MOTIF_GAP = 0.2


def kalimba(f: float, decay: float, dur: float) -> list[float]:
    """The motif voice: a pure note with a soft 12 ms onset, no overtones."""
    dur = max(dur, 4.7 * decay)                  # rings under 1% inside its own buffer
    return tone(lambda t: f, dur, lambda t: soft_onset(t, 0.012) * math.exp(-t / decay), (1.0,))


def motif_notes(out: list[float], at: float = 0.0, gain: float = 1.0, last_decay: float = 0.55,
                gap: float = MOTIF_GAP, octave: float = 1.0) -> None:
    for n, f in enumerate(MOTIF):
        last = n == len(MOTIF) - 1
        overlay(out, kalimba(f * octave, last_decay if last else 0.28, 1.6), at + n * gap, gain * (0.9 + 0.1 * n))


def flourish_finish(out: list[float], seconds: float) -> list[float]:
    out = out[:int(seconds * RATE)]
    return one_shot(mellow(fade_out(out, 0.35), 4800.0), 4.0)


def flourish_stage() -> list[float]:
    """A stage finished: a quicker motif landing on a high C with the middle C under it."""
    out = silence(1.6)
    motif_notes(out, last_decay=0.3, gap=0.14)
    overlay(out, kalimba(1046.5, 0.5, 1.4), 0.44, 0.7)
    overlay(out, kalimba(523.25, 0.6, 1.4), 0.44, 0.35)
    return flourish_finish(out, 1.4)


def flourish_keepsake() -> list[float]:
    """A keepsake earned: the motif, then its echo an octave up, quicker and softer, left ringing."""
    out = silence(2.4)
    motif_notes(out, last_decay=0.35)
    motif_notes(out, at=0.62, gain=0.55, last_decay=0.7, gap=0.15, octave=2.0)
    return flourish_finish(out, 2.2)


def flourish_chapter() -> list[float]:
    """A level finished: the motif climbing low, middle and high, then a tiny twinkle on top (G C up to a high E)."""
    out = silence(2.4)
    motif_notes(out, gain=0.75, last_decay=0.2, gap=0.13, octave=0.5)
    motif_notes(out, at=0.42, gain=0.8, last_decay=0.2, gap=0.13)
    motif_notes(out, at=0.84, gain=0.6, last_decay=0.3, gap=0.13, octave=2.0)
    for n, f in enumerate((1567.98, 2093.0)):
        overlay(out, kalimba(f, 0.22, 0.9), 1.2 + 0.1 * n, 0.4)
    overlay(out, kalimba(1318.51, 0.55, 1.6), 1.42, 0.45)
    return flourish_finish(out, 2.1)


# ---- ability cues (Sleep, Throw aim, wardrobe equip and levels) -------------------------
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


def throw_aim() -> list[float]:
    """Throw: a quiet airy swish as the aim marker turns round at the cone's edge."""
    src, bp, lp = noise(0.2, 913), Biquad("bp", 700, 1.2), Biquad("lp", 1800)
    out = []
    for i, x in enumerate(src):
        u = i / len(src)
        bp.set(600 + 700 * math.sin(math.pi * u))
        out.append(math.sin(math.pi * u) ** 2 * (bp(x) + 0.5 * lp(x)))
    return one_shot(out, 8.0)


def level_up() -> list[float]:
    """Player level reached: one low round chime, a soft C with a little fifth under it, landing at once."""
    out = arp((523.25,), 0.0, 0.2, 0.1, (1.0, 0.1))
    overlay(out, arp((392.0,), 0.0, 0.2, 0.1, (1.0, 0.06)), 0.0, 0.45)
    return one_shot(out)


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


def bowl_plop() -> list[float]:
    """The Bell Arch's fruit dropping back into its bowl: a soft round plop (one low blip that glides up)
    and a tinier second one as the bowl settles. Pure sines, low and rounded, nothing sharp."""
    out = silence(0.26)
    overlay(out, droplet(330.0, 560.0, 0.1, 0.045), 0.0, 1.0)
    overlay(out, droplet(420.0, 640.0, 0.07, 0.03), 0.095, 0.4)
    return one_shot(mellow(out, 3500.0), 6.0)


def small_chime() -> list[float]:
    """A small bell's cute chime (the Bell Arch's top tier): one high pure note, E6, with a soft octave over it,
    quick and gentle. Sines only."""
    out = silence(0.5)
    overlay(out, note(1318.51, 0.13, 0.45, (1.0, 0.0, 0.0)), 0.0, 1.0)
    overlay(out, note(2637.02, 0.06, 0.3, (1.0, 0.0, 0.0)), 0.0, 0.18)
    return one_shot(mellow(out, 5000.0), 6.0)


def whistle_toot() -> list[float]:
    """The wooden whistle: a soft "to-toot", E5 then G5, round pure notes with a slow little wobble and no breath."""
    out = silence(0.5)
    for at, f, dur, gain in ((0.0, 659.25, 0.1, 0.8), (0.13, 783.99, 0.3, 1.0)):
        wobble = lambda t, f=f: f * (1.0 + 0.006 * math.sin(2 * math.pi * 11.0 * t))
        env = lambda t, dur=dur: soft_onset(t, 0.016) * min(1.0, max(0.0, (dur - t) / 0.06))
        overlay(out, tone(wobble, dur, env, (1.0, 0.16, 0.04)), at, gain)
    return one_shot(mellow(out[:int(0.45 * RATE)], 4200.0), 4.0)


def award_jingle() -> list[float]:
    """The award letter's jingle: a quick kalimba run on the After You motif (sol do mi) up to a
    held high do, a soft high mi over it, then a small rising sparkle. Pure notes, no top overtone."""
    run, times, decays = (392.0, 523.25, 659.25, 1046.5), (0.0, 0.10, 0.20, 0.36), (0.3, 0.3, 0.4, 0.9)
    out = silence(2.4)
    for f, at, decay in zip(run, times, decays):
        overlay(out, note(f, decay, 2.4, (1.0,)), at, 0.9)
    overlay(out, note(1318.51, 0.7, 2.4 - times[-1], (1.0,)), times[-1], 0.45)
    for k, f in enumerate((1567.98, 2093.0, 1760.0, 2349.3)):
        overlay(out, note(f, 0.18, 0.8, (1.0,)), 0.74 + k * 0.17, 0.15 - 0.03 * k)
    out = fade_out(mellow(fade_out(out, 0.3), 4500.0)[:int(2.38 * RATE)], 0.12)
    return louder(one_shot(out), G_AWARD)


# ---- goal noises ----------------------------------------------------------------
# One big sound a goal style makes with both pips, and the small one a pip gets alone
# (content/dressing/goal_styles.gd). Cartoon objects, never voices: soft tops, no hiss.
def _reed(freq_at, seconds: float, attack: float, drop: float, harmonics) -> list[float]:
    """A held blown note: a soft start, a level middle and a `drop` second fall to nothing."""
    return tone(freq_at, seconds, lambda t: soft_onset(t, attack) * soft_onset(max(seconds - 0.004 - t, 0.0), drop) ** 2, harmonics)


def noise_bike_horn() -> list[float]:
    """PARP: a high rubbery horn that scoops up, rattles a little and sags off."""
    freq = lambda t: 523.0 * (0.8 + 0.2 * min(t / 0.05, 1.0)) * (1.0 - 0.14 * max(t - 0.34, 0.0) / 0.14)
    out = _reed(freq, 0.48, 0.015, 0.09, (1.0, 0.75, 0.55, 0.35, 0.2, 0.1))
    return soft_finish([x * (1.0 - 0.3 * (0.5 - 0.5 * math.cos(2 * math.pi * 34 * i / RATE))) for i, x in enumerate(out)], 3800.0)


def noise_bike_horn_one() -> list[float]:
    """The bulb wheezing as it fills: a puff of air rising, with a tiny squeak at the top."""
    out = silence(0.4)
    overlay(out, breath(0.34, 301, 500.0, 1800.0, 0.16, 0.2), 0.0, 1.0)
    overlay(out, _reed(lambda t: 820.0 + 500.0 * t / 0.1, 0.1, 0.02, 0.04, (1.0,)), 0.24, 0.12)
    return soft_finish(out, 3000.0)


def noise_trampoline() -> list[float]:
    """BOING: a loose spring wobbling upward, then the smaller second bounce."""
    out = silence(1.15)
    for at, base, seconds, gain in ((0.0, 165.0, 0.8, 1.0), (0.5, 245.0, 0.55, 0.45)):
        freq = lambda t, f=base: f * (1.0 + 0.55 * min(t / 0.12, 1.0) + 0.2 * math.sin(2 * math.pi * 13 * t) * math.exp(-t / 0.3))
        overlay(out, tone(freq, seconds, lambda t, n=seconds: soft_onset(t, 0.012) * math.exp(-t / (n * 0.32)), (1.0, 0.5, 0.2)), at, gain)
    return soft_finish(out, 3200.0)


def noise_trampoline_one() -> list[float]:
    """bip: one little upward blip."""
    return soft_finish(tone(lambda t: 760.0 + 320.0 * min(t / 0.09, 1.0), 0.2, lambda t: soft_onset(t, 0.012) * math.exp(-t / 0.035)), 3500.0)


def _cough(out: list[float], at: float) -> None:
    for k, (gap, gain) in enumerate(((0.0, 1.0), (0.13, 0.7))):
        overlay(out, breath(0.1, 311 + k, 180.0, 900.0, 0.01, 0.035), at + gap, 1.3 * gain)
        overlay(out, pat(190.0 - 30.0 * k, 110.0, 0.09, 0.03, 0.01, (1.0, 0.4)), at + gap, 0.8 * gain)


def noise_boat_hooter() -> list[float]:
    """BWOOOM: a cough, then one long low note; its upper partials carry on a phone."""
    out = silence(2.3)
    _cough(out, 0.0)
    freq = lambda t: 146.8 * (0.9 + 0.1 * min(t / 0.22, 1.0))
    for detune, gain in ((1.0, 1.0), (1.007, 0.6)):
        overlay(out, _reed(lambda t, d=detune: freq(t) * d, 1.75, 0.12, 0.5, (0.8, 1.0, 0.65, 0.4, 0.22, 0.1)), 0.42, gain * 0.55)
    return soft_finish(out, 1700.0)


def noise_boat_hooter_one() -> list[float]:
    """Just the cough."""
    out = silence(0.32)
    _cough(out, 0.0)
    return soft_finish(out, 1700.0)


def _squeak(seconds: float, low: float, high: float) -> list[float]:
    freq = lambda t: (low + (high - low) * math.sin(math.pi * min(t / seconds, 1.0))) * (1.0 + 0.025 * math.sin(2 * math.pi * 27 * t))
    return _reed(freq, seconds, 0.04, 0.09, (1.0, 0.18))


def noise_wheelbarrow() -> list[float]:
    """EEEEK: three turns of a dry wheel, the squeak at the same point of each (GoalStyles turns it in step)."""
    out = silence(1.75)
    for turn in range(3):
        at = 0.55 * turn
        overlay(out, _squeak(0.29, 1150.0, 1560.0), at + 0.12, 0.6)
        overlay(out, breath(0.5, 321, 90.0, 380.0, 0.12, 0.25), at, 0.7)
        overlay(out, pat(150.0, 120.0, 0.07, 0.02, 0.008), at + 0.46, 0.35)
    return soft_finish(out, 3400.0)


def noise_wheelbarrow_one() -> list[float]:
    """The wheel giving one short creak as it takes a little weight."""
    out = _squeak(0.17, 520.0, 700.0)
    return soft_finish([x * (0.65 + 0.35 * math.sin(2 * math.pi * 38 * i / RATE)) for i, x in enumerate(out)], 2800.0)


def _pan(freq: float, seconds: float, decay: float) -> list[float]:
    """One pan struck softly: a round note with two partials out of tune with it."""
    out = silence(seconds)
    for ratio, gain, fall in ((1.0, 1.0, 1.0), (2.32, 0.45, 0.6), (3.85, 0.16, 0.35)):
        overlay(out, tone(lambda t, f=freq * ratio: f, seconds, lambda t, d=decay * fall: soft_onset(t, 0.01) * math.exp(-t / d)), 0.0, gain)
    return out


def noise_stack_of_pans() -> list[float]:
    """CLATTER: pans tumbling, then one lid spinning faster and faster to a stop, last."""
    out = silence(2.35)
    for at, freq, gain in ((0.0, 392.0, 1.0), (0.09, 294.0, 0.9), (0.16, 523.0, 0.7), (0.27, 247.0, 0.9), (0.36, 440.0, 0.65), (0.5, 330.0, 0.6), (0.68, 370.0, 0.4)):
        overlay(out, _pan(freq, 0.5, 0.09), at, gain)
    at, gap = 0.85, 0.15
    while gap > 0.03:
        left = (gap - 0.03) / 0.12
        overlay(out, _pan(660.0 + 90.0 * (1.0 - left), 0.16, 0.035), at, 0.18 + 0.32 * left)
        at, gap = at + gap, gap * 0.87
    overlay(out, _pan(784.0, 0.4, 0.07), at + 0.02, 0.35)
    return soft_finish(out, 3600.0)


def noise_stack_of_pans_one() -> list[float]:
    """One pan's tink."""
    return soft_finish(_pan(587.0, 0.32, 0.07), 3600.0)


def noise_hand_pump() -> list[float]:
    """BUUURP: a long bubbly blurt up the pipe, then a late dribble."""
    freq = lambda t: 118.0 + 45.0 * math.sin(math.pi * min(t / 0.75, 1.0)) - 30.0 * t
    body = _reed(freq, 0.75, 0.04, 0.16, (0.7, 1.0, 0.8, 0.55, 0.35, 0.2, 0.1))
    body = [x * (0.55 + 0.45 * math.sin(2 * math.pi * (19.0 + 6.0 * i / RATE) * i / RATE) ** 2) for i, x in enumerate(body)]
    out = silence(1.75)
    overlay(out, body, 0.0, 0.7)
    for at, f, gain in ((1.08, 900.0, 0.5), (1.3, 720.0, 0.4), (1.47, 1020.0, 0.28)):
        overlay(out, droplet(f, f * 1.7, 0.16, 0.035), at, gain)
    return soft_finish(out, 2600.0)


def noise_hand_pump_one() -> list[float]:
    """A dry gulp: a puff of air and one hollow blip."""
    out = silence(0.3)
    overlay(out, breath(0.14, 331, 200.0, 900.0, 0.05, 0.05), 0.0, 0.7)
    overlay(out, droplet(210.0, 520.0, 0.18, 0.06, (1.0, 0.25)), 0.08, 0.8)
    return soft_finish(out, 2200.0)


def noise_loo() -> list[float]:
    """FLUSH: water swirling away down, gulping as it goes."""
    src, bp = noise(1.5, 341), Biquad("bp", 900, 1.1)
    swirl = []
    for i, x in enumerate(src):
        t = i / RATE
        bp.set(max(260.0, 1100.0 - 620.0 * t) * (1.0 + 0.28 * math.sin(2 * math.pi * (3.5 + 2.5 * t) * t)))
        swirl.append(bp(x) * soft_onset(t, 0.1) * soft_onset(max(1.5 - t, 0.0), 0.6))
    out = silence(2.0)
    overlay(out, cascade(swirl, ("lp", 1900), ("hp", 180)), 0.0, 1.6)
    for at, f in ((0.35, 420.0), (0.62, 350.0), (0.9, 300.0), (1.18, 245.0), (1.42, 190.0), (1.62, 150.0)):
        overlay(out, droplet(f, f * 1.9, 0.16, 0.045, (1.0, 0.25)), at, 0.42)
    return soft_finish(out, 2400.0)


def noise_loo_one() -> list[float]:
    """The dull clunk of a pedal while the tank is still filling."""
    out = silence(0.4)
    overlay(out, thunk(146.0, 0.22, 0.05), 0.0, 1.0)
    overlay(out, thunk(98.0, 0.26, 0.07), 0.07, 0.8)
    return soft_finish(out, 1400.0)


GOAL_NOISES = (noise_bike_horn, noise_bike_horn_one, noise_trampoline, noise_trampoline_one, noise_boat_hooter, noise_boat_hooter_one,
               noise_wheelbarrow, noise_wheelbarrow_one, noise_stack_of_pans, noise_stack_of_pans_one, noise_hand_pump, noise_hand_pump_one,
               noise_loo, noise_loo_one)
# A big noise starts as both pips land on its thing, after their run up: the "hit" second of what
# they do to it (game/assets/characters/pip.json). test_goal_noises keeps the two together.
LANDS = 0.28


def landed(recipe) -> list[float]:
    lead = 0 if recipe.__name__.endswith("_one") else int(LANDS * RATE)
    return [0.0] * lead + recipe()


# Recipes whose level was matched to the clip they replaced, so not peak-normalised.
MATCHED = ("purchase", "award-jingle")

# File name (in game/assets/audio) -> recipe. Keep in step with sound_cues.gd.
CUES = {
    "bell": bell,
    "water-surge": water_surge,
    "birds-1": lambda: bird_call(0),
    "birds-2": lambda: bird_call(1),
    "birds-3": lambda: bird_call(2),
    "birds-far": lambda: bird_call(3),
    "tick": tick,
    "sparkle": sparkle,
    "purchase": lambda: louder(purchase(), G_PURCHASE),
    "ability-doze": ability_doze,
    "throw-aim": throw_aim,
    "ability-equip": ability_equip,
    "level-up": level_up,
    "ability-up-2": ability_up_2,
    "ability-up-3": ability_up_3,
    "flourish-stage": flourish_stage,
    "flourish-keepsake": flourish_keepsake,
    "flourish-chapter": flourish_chapter,
    "fuel-glug": fuel_glug,
    "fuel-puff": fuel_puff,
    "award-jingle": award_jingle,
    "bowl-plop": bowl_plop,
    "small-chime": small_chime,
    "whistle-toot": whistle_toot,
    **surface_cues(),
    **{recipe.__name__.replace("_", "-"): partial(landed, recipe) for recipe in GOAL_NOISES},
}
APPROVED = {
    "bell": "5c538dd5a486f328eb493e6d36d1c8be6b4ed46b6ffdb54881fd2b8d62184f32",
    "water-surge": "285300afaef13c4f5b5c0fea874894f09db4beee577c897007fb95de6ad18138",
    "birds-1": "81d1f24f084dd1790968eed93f0abd911b8556d6427ec6c1f77b9dc9fde6d143",
    "birds-2": "5ef55ebcc385d8cd192de5ca1a96c31ac1f690300fbdf5575e629f23044ca512",
    "birds-3": "f274b882c39be16a966323a42cb34e13b233f23a74758af78ab2d50120208b8e",
    "birds-far": "73e5f7602c8d917bc9c06209c4796216a2979b7a676383158a20f2bba7cd442e",
    "tick": "349de2096de8ce965ac139effddc5e90430af17e51e017bc7b0fcb8686d7ffa1",
    "sparkle": "b87bbf727ea49ea4b309b1f7ca0f01d8aff2edc2c52d4a8b5628c48d765b9b01",
    "purchase": "fb131c1e03d912550f731beb1173e4ce08b3a550385dffd2a73450a924cf654d",
    "ability-doze": "266daa6a0a258e97329f5adce067b780316bf5af3dcd3fb88b62c6b24b3afef0",
    "throw-aim": "96ea1cf7ed60a2fc38f98f2f8ea6c8d72374d7271b249909f96824ca8d0bc628",
    "ability-equip": "2d5be209089088862b25830bb72a829fb6536f595a519af1eaebca1fefcfead4",
    "level-up": "7f7cab0859f6e3265a93dc0ba814f332573161e53745db5da5bacc27e94cb7bb",
    "ability-up-2": "a2f8f8c6fe55591fd131232f318a60b5e753ef8b85d5c4dcc293cf92c48d96b6",
    "ability-up-3": "a1ac4a6220649978f9475ae45073d87923508856f26913ea487b6f008a3a3e47",
    "hop-grass-1": "41d8c94c078769845d6255fdeb9ab91d415d8735e9a52791b883c049924b6c6b",
    "hop-grass-2": "8dba0839cfdbe5b1344ca26acff256a959ef97de5eb41584b655e673f011c2e9",
    "hop-sand-1": "e72989ab335ef104baa0800100a47719358faba332b85e9d9049450c60c12b4c",
    "hop-sand-2": "d2842ef3405c527321c35cc828fe46ca0a3f7e12a6d3ef42f8c2b78c1203c9de",
    "flourish-stage": "5d3a81f4bb493f42ac86f84a91f6b30a007d489ec82985dd3d4c5ff7e347fe61",
    "flourish-keepsake": "c59ab578353c83c855e5c0bb4d125c2a128ddc2866e01b1e6b3f675e5284695e",
    "flourish-chapter": "0924eaf8be7eccbec84554e8df63b14cff933207bc9c3c3173d9fba268bc3eb7",
    "fuel-glug": "ddecd8fd383d240b439db9b710fb7e138349cc5909acb0cc144ad385c16c8aca",
    "fuel-puff": "123b42f27a9ded542dc8a269cc63738f827cc2209ad6c42899f551ee7861dcd9",
    "small-chime": "8800c20e97390bf2094a029d0612588d0b07d9b7e9880a322cc99d4eea403ea7",
    "bowl-plop": "0eba14724e8b400d04474325bffcbda09f1f600d42a8386544dd37f2b9ed1cca",
    "whistle-toot": "c74a0563b0ca95f8792856ddc039d2aec5bbe3da421099e82c9ad97aa8e11081",
    "award-jingle": "0192f577a5e434f8784e4dfc0e5090ff682d8a98e411d0dc18b9da436bdbf5dd",
    "step-wood-1": "c2fb00b9f8d222dddaa6722535deacdd634e04e1c9d56099b7def065783fb62d",
    "step-wood-2": "225d6098b08aed89300e672f62d8ded108b86630e9e0685ce79094e347907da1",
    "step-wood-3": "090a04d3fcc5c9dbf52548d2a0af1a121aca029962e78d1244b7acd6f801ebb3",
    "step-wood-4": "ea49d10d81dd08b64efaaeca950d698b683f8a99d125d3b642faaaa603b55d63",
    "step-stone-1": "0b11806820c44ae84e775f0cf7e8f48d451c737731f6a63e88fd0729f2e0f1c6",
    "step-stone-2": "7654d74a0694254c42317fcd0c5f1a71d94f0c1c32bc90cf8d7a4c505c14ac59",
    "step-stone-3": "bdeaf4e264b39d0e5f1a70d9e7fa05abe6faf8adef7ace8e4e6c5b69c94e7c9b",
    "step-stone-4": "6c97b97a79528ff80fb836a7bfb65439d8f271603438a34245403fcabfd88331",
    "step-grass-1": "bf0fef6e683c984aa6587fe7e44ef2cee72074ca0b72014645db115508daf966",
    "step-grass-2": "2593e7ac80eda317a118be36f349ef69c7709b1d2e1e15f167ca8c1e7f4704f3",
    "step-grass-3": "c0a9c4b9f8370af8170ca5f6cbf46fa703b2c6fc160b4dcb4f4d3f4286d64e67",
    "step-grass-4": "33b86787ace725600f63b547884f2a9f8bf3aab8fce65835256b35c95d7f6037",
    "step-sand-1": "19fb21f089070d20fa4525dcf12d2c9a95aec44867ac2fdb87bdbf851a2a47af",
    "step-sand-2": "0c0ab70bd93dd3224d18094f12a0debf309f6c9c25b0adfe0915a07b56ba1235",
    "step-sand-3": "efec774e6b13961a1a31df4f0d5a1db90dd5e9085e52f0a5787e285ee6c1fccb",
    "step-sand-4": "07bf817646bc937ce94083a356661f4f7a0d2c26cef8213113bb0f7716754477",
    "noise-bike-horn": "4f472ee0bc20cc02c27e700c9538b50b5baf0c7b478a2f140a0de91c225cd3f6",
    "noise-bike-horn-one": "63fc2aa5e4d47201eef6a79310804543cb336eb821dd22775d4af6bf110a3400",
    "noise-trampoline": "28b7d9b5bb0e3aa0350fecc4b02d0e265ffe187490efc4cde74b63f52136a92a",
    "noise-trampoline-one": "aa951eb3fa436d99c78049ccdfb65f19ea2ad37854d9bf201370ab5a110099b1",
    "noise-boat-hooter": "eb60013b625c8ca907f316b4eb7017412604f9a0cadd17778af52c36549bc77e",
    "noise-boat-hooter-one": "cff6862ee0dbb3213a2668219ce42b07212c6dd3761f42a04c8034753f9d2085",
    "noise-wheelbarrow": "211dc819574256d37e87d0b2b99223c47ec04283e594032fba6d056f8d510a2f",
    "noise-wheelbarrow-one": "93a100f5d8bf1c835de51d4794468c5187d62d11f5d9fbb0a8bc69cb69b96ed1",
    "noise-stack-of-pans": "e78ce2f9b0b3b8f9168ac8ff0f67756f60fbf0da0ca45d5172fabe9f88f11363",
    "noise-stack-of-pans-one": "e88522e520edaf4c1ef19e765952f3235ef6aea6d3cfa205531a5969d19a7a78",
    "noise-hand-pump": "c86ae5565eca24765bbbb8e864f9d2d60cbb19af960f1594e9f26c9298df442d",
    "noise-hand-pump-one": "084c9322621f7920e2f803fe9c4b1e7dbb9b551c06e851c53bc557cff5439b77",
    "noise-loo": "2cdce6d4f114c0131376ccd725dce615b4697922053e665bc0b3c776d6fa56b3",
    "noise-loo-one": "41e760a2497a0459a2993f92e19f3bb3a17ef5864075e326fdb3d1043c503aff",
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
