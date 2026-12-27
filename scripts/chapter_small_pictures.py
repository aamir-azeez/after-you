"""Makes the small picture each world-picker line draws, beside its big one:
game/assets/<folder>/small/<name>.png, its corners already round, and
<name>.png.sha256 beside it, the SHA-256 of the big file it was made from.
test_solo_picker fails while a small picture's sha256 no longer matches its big
one, so after replacing a big picture run this again:
    python scripts/chapter_small_pictures.py [<worktree>]
new_chapter.py makes the small picture of a new chapter the same way.
"""
from __future__ import annotations
import hashlib
import io
from pathlib import Path
import sys

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SIZE = (216, 120)   # about twice the line's 104 x 58
RADIUS = 17         # the line's 8 at that scale
OVER = 4            # corners drawn large, then shrunk, so they are smooth
# Every chapter thumbnail is a picker picture. Of the Full Journey pictures, these
# five are; turn-of-the-tide's picker picture is its chapter thumbnail.
FOLDERS = {
    "chapter_thumbnails": None,
    "paid_levels": ("a-house-for-two", "conservatory", "long-way-home", "rolling-home", "sleeping-lighthouse"),
}


def _mask() -> Image.Image:
    mask = Image.new("L", (SIZE[0] * OVER, SIZE[1] * OVER), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, mask.width - 1, mask.height - 1], RADIUS * OVER, fill=255)
    return mask.resize(SIZE, Image.LANCZOS)


_MASK = _mask()


def small_bytes(big: bytes) -> bytes:
    """The small PNG made from a big picture's bytes, the same way for every chapter."""
    picture = Image.open(io.BytesIO(big)).convert("RGB")
    width = min(picture.width, round(picture.height * SIZE[0] / SIZE[1]))
    height = min(picture.height, round(picture.width * SIZE[1] / SIZE[0]))
    left, top = (picture.width - width) // 2, (picture.height - height) // 2
    small = picture.crop((left, top, left + width, top + height)).resize(SIZE, Image.LANCZOS)
    small.putalpha(_MASK)
    out = io.BytesIO()
    small.save(out, format="PNG", optimize=True)
    return out.getvalue()


def stage_bytes(big: bytes) -> bytes:
    """A stage's WEBP picture from a big picture's bytes (a new chapter's placeholder)."""
    out = io.BytesIO()
    Image.open(io.BytesIO(big)).convert("RGB").save(out, format="WEBP")
    return out.getvalue()


def sidecar_bytes(big: bytes) -> bytes:
    """The SHA-256 of the big picture, written beside its small copy."""
    return hashlib.sha256(big).hexdigest().encode("ascii")


def write_small(big_path: Path) -> None:
    """Writes the small copy and its sidecar for one big picture file."""
    big = big_path.read_bytes()
    small_dir = big_path.parent / "small"
    small_dir.mkdir(exist_ok=True)
    (small_dir / big_path.name).write_bytes(small_bytes(big))
    (small_dir / (big_path.name + ".sha256")).write_bytes(sidecar_bytes(big))


def main(argv: list[str]) -> int:
    repo = Path(argv[0]).resolve() if argv else ROOT
    for folder, names in FOLDERS.items():
        root = repo / "game" / "assets" / folder
        for path in sorted(root.glob("*.png")):
            if names is None or path.stem in names:
                write_small(path)
                print(f"small {path.relative_to(repo).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
