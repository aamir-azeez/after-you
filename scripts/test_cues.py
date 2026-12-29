"""Checks the synthesised world cues: each shipped WAV is the approved one
(pinned hash), its recipe still makes it (to within one PCM step), and every
clip is clean (no clipping, no edge clicks).
Measurements only; listening is still the owner's.
Run: python3 scripts/test_cues.py
"""
from __future__ import annotations

import hashlib
import io
import math
from pathlib import Path
import struct
import sys
import unittest
import wave

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_cues  # noqa: E402

RENDERED: dict[str, bytes] = {}


def rendered(name: str) -> bytes:
    if name not in RENDERED:
        RENDERED[name] = generate_cues.render(name)
    return RENDERED[name]


def samples(data: bytes) -> tuple[int, list[float]]:
    with wave.open(io.BytesIO(data), "rb") as clip:
        assert (clip.getnchannels(), clip.getsampwidth()) == (1, 2)
        rate, pcm = clip.getframerate(), clip.readframes(clip.getnframes())
    return rate, [s / 32768.0 for s in struct.unpack(f"<{len(pcm)//2}h", pcm)]


def ability_wav(name: str) -> bytes:
    return rendered(name) if name in generate_cues.CUES else (generate_cues.OUT / f"{name}.wav").read_bytes()


class CuesTest(unittest.TestCase):
    def test_every_cue_is_pinned_and_shipped(self) -> None:
        self.assertEqual(set(generate_cues.APPROVED), set(generate_cues.CUES))
        for name in generate_cues.CUES:
            with self.subTest(name=name):
                shipped = generate_cues.OUT / f"{name}.wav"
                self.assertTrue(shipped.is_file(), f"{shipped} is missing")
                self.assertEqual(hashlib.sha256(shipped.read_bytes()).hexdigest(), generate_cues.APPROVED[name],
                                 "the shipped WAV is not the approved sound")

    def test_recipes_still_make_the_shipped_sound(self) -> None:
        # Another platform's maths library may round a sample the other way,
        # so a fresh render may differ from the shipped file by one step.
        for name in generate_cues.CUES:
            with self.subTest(name=name):
                rate, fresh = samples(rendered(name))
                shipped_rate, shipped = samples((generate_cues.OUT / f"{name}.wav").read_bytes())
                self.assertEqual((rate, len(fresh)), (shipped_rate, len(shipped)))
                worst = max(abs(a - b) for a, b in zip(fresh, shipped)) * 32768
                self.assertLessEqual(worst, 1.0, "the recipe no longer makes the shipped sound")

    def test_clips_are_clean(self) -> None:
        for name in generate_cues.CUES:
            with self.subTest(name=name):
                rate, values = samples(rendered(name))
                self.assertEqual(rate, generate_cues.RATE)
                peak = max(abs(v) for v in values)
                if name in generate_cues.MATCHED:
                    self.assertLessEqual(20 * math.log10(peak), -3.0, "leaves headroom")
                else:
                    self.assertLessEqual(20 * math.log10(peak), -9.5, "leaves headroom like the other assets")
                    self.assertGreater(20 * math.log10(peak), -10.5)
                self.assertLess(abs(values[0]) + abs(values[-1]), 2e-4, "one-shot starts and ends at zero")

    def test_ability_cues_fit_their_moments(self) -> None:
        # Sleep, the throw aim and the wardrobe level cues are synthesised; the rest are ElevenLabs WAV files. (shortest, longest) seconds, tight to how the game uses each: the
        # rewards land at once and are quick, the throw ticks are tiny.
        bounds = {"ability-doze": (0.6, 0.9), "swap-sparkle": (0.5, 0.75), "throw-charge": (0.08, 0.18),
                  "throw-aim": (0.12, 0.25), "lifesaver-pop": (0.45, 0.65), "ability-equip": (0.35, 0.55),
                  "ability-up-2": (0.45, 0.65), "ability-up-3": (0.6, 0.85), "level-up": (0.7, 1.1)}
        for name, (low, high) in bounds.items():
            with self.subTest(name=name):
                rate, values = samples(ability_wav(name))
                self.assertGreaterEqual(len(values) / rate, low)
                self.assertLessEqual(len(values) / rate, high)
        # Rewards start at once: the first 15 ms already carry sound.
        for name in ("lifesaver-pop", "ability-equip", "ability-up-2", "ability-up-3", "level-up"):
            with self.subTest(name=name):
                rate, values = samples(ability_wav(name))
                self.assertGreater(max(abs(v) for v in values[: int(0.015 * rate)]), 0.05, "no lead-in")

    def test_tone_never_cuts_a_ringing_note_or_folds_harmonics(self) -> None:
        # A long decay rendered short still ends below 1% of its peak (no click at the cut).
        note = generate_cues.tone(lambda t: 440.0, 0.1, lambda t: math.exp(-t / 5.0))
        self.assertLess(abs(note[-1]), 0.01 * max(abs(v) for v in note))
        # A harmonic that would pass 0.45 * RATE is dropped: the note holds no energy above it.
        rate, limit = generate_cues.RATE, 0.45 * generate_cues.RATE
        freq = 3000.0                                    # the 4th harmonic, 12 kHz, would fold back
        high = generate_cues.tone(lambda t: freq, 0.2, lambda t: 1.0, (1.0, 0.0, 0.0, 0.8))
        power = lambda f: abs(sum(v * complex(math.cos(2 * math.pi * f * i / rate), -math.sin(2 * math.pi * f * i / rate))
                                  for i, v in enumerate(high))) / len(high)
        self.assertGreater(power(freq), 0.3)
        for f in (4 * freq, rate - 4 * freq, 10000.0, 9000.0):
            self.assertLess(power(f), 0.01, f"energy at {f} Hz")
        self.assertGreater(limit, freq)

    def test_flourishes_are_short_and_start_on_the_motif(self) -> None:
        # 1 to 2.5 s; each begins with the motif's first note (G4, 392 Hz) inside its first 0.05 s,
        # the chapter one an octave down (G3), since its motif climbs low, middle, high.
        for name, first in (("flourish-stage", 1.0), ("flourish-keepsake", 1.0), ("flourish-chapter", 0.5)):
            with self.subTest(name=name):
                rate, values = samples(rendered(name))
                self.assertGreaterEqual(len(values) / rate, 1.0)
                self.assertLessEqual(len(values) / rate, 2.5)
                head = values[: int(0.19 * rate)]
                crossings = sum(1 for a, b in zip(head, head[1:]) if a < 0 <= b)
                self.assertAlmostEqual(crossings / 0.19, generate_cues.MOTIF[0] * first, delta=40.0 * first, msg="starts on the motif's first note")

    def test_step_and_hop_cues_fit_their_moments(self) -> None:
        # A footstep stays at 0.11 s or less like the originals; a hop landing is a touch longer.
        for name in generate_cues.surface_cues():
            low, high = (0.09, 0.11) if name.startswith("step-") else (0.12, 0.16)
            with self.subTest(name=name):
                rate, values = samples(rendered(name))
                self.assertGreaterEqual(len(values) / rate, low)
                self.assertLessEqual(len(values) / rate, high)
                # Soft attack: the first millisecond carries almost nothing.
                self.assertLess(max(abs(v) for v in values[: int(0.001 * rate)]), 0.05)

    def test_envelope_cues_fit_their_tween_steps(self) -> None:
        # The ElevenLabs clips for the chapter letter opening (presentation/letter/letter_view.gd open()),
        # each no longer than its tween step: the flip 0.32 s, the seal pop 0.18 s, the flap 0.24 s,
        # the slide 0.46 s (0.08 s delay + 0.4 s rise less a hair), the one unfold of an instant open.
        bounds = {"envelope-flip": (0.18, 0.32), "envelope-seal": (0.12, 0.13), "envelope-flap": (0.2, 0.25),
                  "envelope-slide": (0.35, 0.37),"envelope-unfold": (0.36, 0.45)}
        for name, (low, high) in bounds.items():
            with self.subTest(name=name):
                rate, values = samples((generate_cues.OUT / f"{name}.wav").read_bytes())
                self.assertEqual(rate, generate_cues.RATE)
                self.assertGreaterEqual(len(values) / rate, low)
                self.assertLessEqual(len(values) / rate, high)
                self.assertLessEqual(20 * math.log10(max(abs(v) for v in values)), -3.0, "leaves headroom")
                self.assertLess(abs(values[0]) + abs(values[-1]), 2e-3, "starts and ends at zero")

    def test_award_jingle_fits_the_letter_reveal(self) -> None:
        # The one-time award letter's jingle (content/award_letter.gd "cue", played by letter_view.gd when the paper is out).
        rate, values = samples((generate_cues.OUT / "award-jingle.wav").read_bytes())
        self.assertEqual(rate, generate_cues.RATE)
        self.assertGreaterEqual(len(values) / rate, 2.35)
        self.assertLessEqual(len(values) / rate, 2.41)
        self.assertLessEqual(20 * math.log10(max(abs(v) for v in values)), -3.0, "leaves headroom")
        self.assertLess(abs(values[0]) + abs(values[-1]), 2e-3, "starts and ends at zero")

    def test_item_foley_fits_its_moments(self) -> None:
        # item-up/down-<material>-<n>.wav (ElevenLabs takes; the cloth pick-ups are synthesised): mono, 22050 Hz, quick, soft and clean.
        # (shortest, longest) seconds: a pick-up is a quick lift, a put-down may settle a moment longer.
        bounds = {"up": (0.15, 0.35), "down": (0.25, 0.40)}
        found = sorted(generate_cues.OUT.glob("item-*-*-*.wav"))
        materials = {"wood", "stone", "metal", "glass", "cloth", "fruit-seed", "shell", "paper", "tech", "crystal"}
        self.assertEqual({(p.stem.split("-")[1], "-".join(p.stem.split("-")[2:-1])) for p in found},
                         {(d, m) for d in bounds for m in materials})
        for path in found:
            with self.subTest(name=path.stem):
                rate, values = samples(path.read_bytes())
                low, high = bounds[path.stem.split("-")[1]]
                self.assertEqual(rate, generate_cues.RATE)
                self.assertGreaterEqual(len(values) / rate, low)
                self.assertLessEqual(len(values) / rate, high)
                self.assertLessEqual(20 * math.log10(max(abs(v) for v in values)), -2.5, "leaves headroom")
                self.assertLess(abs(values[0]) + abs(values[-1]), 2e-3, "starts and ends at zero")

    def test_goal_lit_fits_its_moment(self) -> None:
        # The goal's ElevenLabs take is 0.8 s; tight bounds around that length.
        rate, values = samples((generate_cues.OUT / "goal-lit.wav").read_bytes())
        self.assertGreaterEqual(len(values) / rate, 0.78)
        self.assertLessEqual(len(values) / rate, 0.82)


if __name__ == "__main__":
    unittest.main()
