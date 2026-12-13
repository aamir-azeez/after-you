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
        # (shortest, longest) seconds, tight to how the game uses each: the
        # rewards land at once and are quick, the throw ticks are tiny.
        bounds = {"ability-doze": (0.6, 0.9), "swap-sparkle": (0.5, 0.75), "throw-charge": (0.08, 0.18),
                  "throw-aim": (0.12, 0.25), "lifesaver-pop": (0.45, 0.65), "ability-equip": (0.35, 0.55),
                  "ability-up-2": (0.45, 0.65), "ability-up-3": (0.6, 0.85)}
        for name, (low, high) in bounds.items():
            with self.subTest(name=name):
                rate, values = samples(rendered(name))
                self.assertGreaterEqual(len(values) / rate, low)
                self.assertLessEqual(len(values) / rate, high)
        # Rewards start at once: the first 15 ms already carry sound.
        for name in ("lifesaver-pop", "ability-equip", "ability-up-2", "ability-up-3"):
            with self.subTest(name=name):
                rate, values = samples(rendered(name))
                self.assertGreater(max(abs(v) for v in values[: int(0.015 * rate)]), 0.05, "no lead-in")

    def test_flourishes_are_short_and_start_on_the_motif(self) -> None:
        # 1 to 2.5 s; each begins with the motif's first note (G4, 392 Hz) inside its first 0.05 s.
        for name in ("flourish-stage", "flourish-keepsake", "flourish-chapter"):
            with self.subTest(name=name):
                rate, values = samples(rendered(name))
                self.assertGreaterEqual(len(values) / rate, 1.0)
                self.assertLessEqual(len(values) / rate, 2.5)
                head = values[: int(0.19 * rate)]
                crossings = sum(1 for a, b in zip(head, head[1:]) if a < 0 <= b)
                self.assertAlmostEqual(crossings / 0.19, generate_cues.MOTIF[0], delta=40.0, msg="starts on G4")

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


if __name__ == "__main__":
    unittest.main()
