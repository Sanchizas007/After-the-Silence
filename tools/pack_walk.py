"""Pack the rendered RGBA frames into the eight runtime atlases (requires Pillow)."""
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageFilter

RENDER_SIZE = (256, 256)
CROP = (56, 24, 200, 252)
CELL_WIDTH = CROP[2] - CROP[0]
CELL_HEIGHT = CROP[3] - CROP[1]
COLUMNS = 13
POSES = (32, 16, 16)
NAMES = ("maxim", "iryna")


def retain_cloth_detail(pose):
    # Bring out the painted creases after scaling to game size. Skip the edge
    # pixels so contrast across the transparent border does not form a halo.
    alpha = pose.getchannel("A")
    interior = alpha.filter(ImageFilter.MinFilter(3))
    pigment = pose.convert("RGB")
    detail = pigment.filter(ImageFilter.UnsharpMask(radius=1.15, percent=36, threshold=4))
    result = Image.composite(detail, pigment, interior)
    result.putalpha(alpha)
    return result


def pack(source: Path, art: Path):
    shutil.copyfile(source / "boot_contacts.gd", art / "boot_contacts.gd")
    for direction in sorted(source.iterdir()):
        if not direction.is_dir():
            continue
        frames = [direction / f"{name}-{level}-{index:02}.png"
                  for name in NAMES for level, count in enumerate(POSES) for index in range(count)]
        frames += [direction / f"{name}-idle.png" for name in NAMES]
        rows = (len(frames) + COLUMNS - 1) // COLUMNS
        sheet = Image.new("RGBA", (COLUMNS * CELL_WIDTH, rows * CELL_HEIGHT))
        for index, frame in enumerate(frames):
            with Image.open(frame) as pose:
                if pose.mode != "RGBA" or pose.size != RENDER_SIZE:
                    raise ValueError(f"Unexpected render size or format: {frame}")
                left, top, right, bottom = pose.getchannel("A").getbbox()
                if left < CROP[0] or top < CROP[1] or right > CROP[2] or bottom > CROP[3]:
                    raise ValueError(f"Character extends beyond the atlas cell: {frame}")
                if frame.stem.endswith("-idle"):
                    # The foot origin is at .793 of the render height. Protect
                    # the in-game scale even if a camera or rig is refitted.
                    projected_height = (.793 - top / RENDER_SIZE[1]) * 2.28
                    minimum = 1.39 if frame.stem.startswith("maxim") else 1.31
                    if not minimum <= projected_height <= minimum + .12:
                        raise ValueError(f"Standing height outside the bunker scale: {frame}")
                location = ((index % COLUMNS) * CELL_WIDTH, (index // COLUMNS) * CELL_HEIGHT)
                sheet.paste(retain_cloth_detail(pose.crop(CROP)), location)
        sheet.save(art / f"footsteps_{direction.name}.webp", lossless=True, method=6)


if __name__ == "__main__":
    pack(Path(sys.argv[1]), Path(sys.argv[2]))
