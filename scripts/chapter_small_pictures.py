"""Makes the two smaller copies of each chapter picture beside its big one:
game/assets/<folder>/small/<name>.png (a replay's row, corners already round) and
game/assets/<folder>/tile/<name>.webp (a level's tile on the world picker), each
with a .sha256 beside it, the SHA-256 of the big file it was made from.
test_solo_picker fails while a copy's sha256 no longer matches its big one, so
after replacing a big picture run this again:
    python scripts/chapter_small_pictures.py [<worktree>]
new_chapter.py makes the copies of a new chapter the same way.
"""
from __future__ import annotations
import hashlib
import io
from pathlib import Path
import sys

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SIZE = (216, 120)   # about twice the row's 104 x 58
TILE_SIZE = (480, 270)
TILE_QUALITY = 90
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


def _fitted(big: bytes, size: tuple[int, int]) -> Image.Image:
    """The middle of a big picture at `size`'s shape, scaled to it."""
    picture = Image.open(io.BytesIO(big)).convert("RGB")
    width = min(picture.width, round(picture.height * size[0] / size[1]))
    height = min(picture.height, round(picture.width * size[1] / size[0]))
    left, top = (picture.width - width) // 2, (picture.height - height) // 2
    return picture.crop((left, top, left + width, top + height)).resize(size, Image.LANCZOS)


def small_bytes(big: bytes) -> bytes:
    """The small PNG made from a big picture's bytes, the same way for every chapter."""
    small = _fitted(big, SIZE)
    small.putalpha(_MASK)
    out = io.BytesIO()
    small.save(out, format="PNG", optimize=True)
    return out.getvalue()


def tile_bytes(big: bytes) -> bytes:
    """The WEBP a level's tile draws, from a big picture's bytes."""
    out = io.BytesIO()
    _fitted(big, TILE_SIZE).save(out, format="WEBP", quality=TILE_QUALITY, method=6)
    return out.getvalue()


def stage_bytes(big: bytes) -> bytes:
    """A stage's WEBP picture from a big picture's bytes (a new chapter's placeholder)."""
    out = io.BytesIO()
    Image.open(io.BytesIO(big)).convert("RGB").save(out, format="WEBP")
    return out.getvalue()


def sidecar_bytes(big: bytes) -> bytes:
    """The SHA-256 of the big picture, written beside its small copy."""
    return hashlib.sha256(big).hexdigest().encode("ascii")


def copies(big: bytes, name: str) -> dict[str, bytes]:
    """Every copy and sidecar of a big picture named `name`.png, by path beside it."""
    sidecar = sidecar_bytes(big)
    return {
        f"small/{name}.png": small_bytes(big),
        f"small/{name}.png.sha256": sidecar,
        f"tile/{name}.webp": tile_bytes(big),
        f"tile/{name}.webp.sha256": sidecar,
    }


def write_small(big_path: Path) -> None:
    """Writes the copies of one big picture file."""
    for relative, data in copies(big_path.read_bytes(), big_path.stem).items():
        target = big_path.parent / relative
        target.parent.mkdir(exist_ok=True)
        target.write_bytes(data)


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
