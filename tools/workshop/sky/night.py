"""Stars, Milky Way and Moon.

- stars.bin: the 9,096 stars of the Yale catalogue (Bright Star Catalogue, 5th edition), then 26,000 fainter ones found
  in the image of NASA. Seven numbers each: direction (x towards the vernal equinox, z towards the north pole),
  magnitude, colour (red, green, blue);
- milky_way.hdr: glow of NASA's "Deep Star Maps 2020", without its stars;
- moon.png: visible side, from NASA's "CGI Moon Kit".
"""

import gzip

import cv2
import numpy as np
import OpenEXR

from workshop import godot_import
from workshop.paths import FREE_ASSETS

SOURCES = FREE_ASSETS / "night"
WAVELENGTHS = np.array([610.0, 549.0, 468.0])  # red, green, blue (nm)
WHITE = 6600  # temperature of a white star (K)
FAINT_STARS = 26000
MOON_SIDE = 512  # pixels


# ---------------------------------------------------------------- catalogue
def _black_body(temperature):
    return 1 / (WAVELENGTHS**5 * (np.exp(1.4388e7 / (WAVELENGTHS * temperature)) - 1))


def _colour(index):
    """From the colour index B-V, by the temperature (formula of Ballesteros)."""
    temperature = 4600 * (1 / (0.92 * index + 1.7) + 1 / (0.92 * index + 0.62))
    colour = _black_body(temperature) / _black_body(WHITE)
    return colour / colour.max()


def _star(line):
    """The columns are those of the "ReadMe" of the catalogue."""
    hours = int(line[75:77]) + int(line[77:79]) / 60 + float(line[79:83]) / 3600
    degrees = int(line[84:86]) + int(line[86:88]) / 60 + int(line[88:90]) / 3600
    around, up = np.radians(hours * 15), np.radians(degrees * (-1 if line[83] == "-" else 1))
    index = float(line[109:114]) if line[109:114].strip() else 0.4
    direction = np.cos(up) * np.cos(around), np.cos(up) * np.sin(around), np.sin(up)
    return [*direction, float(line[102:107]), *_colour(index)]


def _catalogue():
    """From the brightest to the faintest. A few entries, novae or errors, have no place in the sky."""
    lines = gzip.decompress((SOURCES / "bsc5.dat.gz").read_bytes()).decode("latin-1").splitlines()
    stars = np.array([_star(line) for line in lines if line[75:90].strip()])
    return stars[np.argsort(stars[:, 3])]


# ---------------------------------------------------------------- Milky Way
def _read_exr(file):
    with OpenEXR.File(str(file)) as picture:
        channels = picture.channels()
        for name in ("RGB", "RGBA"):
            if name in channels:
                return np.asarray(channels[name].pixels[..., :3], "f4")
        return np.asarray(np.dstack([channels[name].pixels for name in "RGB"]), "f4")


def _glow(sky):
    """The stars too faint to be seen one by one make a grain: it is smoothed out. The two edges touch each other."""
    around = np.log(np.concatenate([sky[:, -16:], sky, sky[:, :16]], 1) + 0.002)
    around = np.dstack([cv2.medianBlur(around[..., k].copy(), 5) for k in range(3)])
    around = cv2.bilateralFilter(cv2.GaussianBlur(around, (0, 0), 1.3), 11, 0.5, 4)
    return (np.exp(around) - 0.002)[:, 16:-16]


def _faint_stars(sky, glow):
    """The brightest points of the image, drawn like the stars of the catalogue and just fainter: they make the powdery
    look of the Milky Way."""
    height, width = sky.shape[:2]
    excess = (sky - glow).max(2)
    up = (0.5 - (np.arange(height) + 0.5) / height) * np.pi
    peak = (excess >= cv2.dilate(excess, np.ones((3, 3), np.uint8))) & (excess > 0.02)
    rows, columns = np.nonzero(peak)
    order = np.argsort(-excess[rows, columns])[: int(FAINT_STARS * 1.6)]
    # near the poles the image is stretched, and shows too many of them
    kept = np.random.default_rng(1).random(len(order)) < np.cos(up[rows[order]]) ** 0.5
    order = order[kept][:FAINT_STARS]
    rows, columns = rows[order], columns[order]
    up, around = up[rows], (0.5 - (columns + 0.5) / width) * 2 * np.pi
    colour = sky[rows, columns]
    colour = colour / colour.max(1, keepdims=True)
    magnitude = 6.3 + 1.5 * (np.arange(len(order)) / len(order)) ** 0.7
    return np.column_stack([np.cos(up) * np.cos(around), np.cos(up) * np.sin(around), np.sin(up), magnitude, colour])


def save_stars(folder):
    """Also the Milky Way. Returns the number of stars."""
    sky = np.maximum(_read_exr(SOURCES / "milkyway_2020_4k.exr"), 0)
    glow = _glow(sky)
    file = folder / "milky_way.hdr"
    cv2.imwrite(str(file), np.maximum(glow, 0)[..., ::-1])
    godot_import.compressed_texture(file, compress__high_quality="false", process__fix_alpha_border="false")
    stars = np.concatenate([_catalogue(), _faint_stars(sky, glow)]).astype("<f4")
    (folder / "stars.bin").write_bytes(stars.tobytes())
    return len(stars)


# ---------------------------------------------------------------- Moon
def save_moon(folder):
    """The map of the Moon seen as a ball, from very far. Around the disc, the colour of its edge."""
    ground = cv2.imread(str(SOURCES / "moon.jpg")).astype("f4")
    y, x = np.mgrid[0:MOON_SIDE, 0:MOON_SIDE]
    x, y = (x + 0.5) / MOON_SIDE * 2 - 1, 1 - (y + 0.5) / MOON_SIDE * 2
    inside = np.minimum(1, 0.999 / np.maximum(np.hypot(x, y), 1e-6))
    x, y = x * inside, y * inside
    z = np.sqrt(np.maximum(1 - x * x - y * y, 0))
    longitude, latitude = np.arctan2(x, z), np.arcsin(y)
    column = (longitude / (2 * np.pi) + 0.5) * ground.shape[1] - 0.5
    row = (0.5 - latitude / np.pi) * ground.shape[0] - 0.5
    disc = cv2.remap(ground, column.astype("f4"), row.astype("f4"), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    file = folder / "moon.png"
    cv2.imwrite(str(file), disc)
    godot_import.note(
        file,
        godot_import.TEXTURE,
        compress__mode=0,
        compress__high_quality="false",
        mipmaps__generate="true",
        process__fix_alpha_border="false",
        detect_3d__compress_to=0,
    )
