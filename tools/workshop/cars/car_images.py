"""Images of the cars of the players: colour, properties of the surface, lamps.

<car>_<sheet>_c.png colour, <car>_<sheet>_p.png properties (red: roughness, green: metal), <car>_<sheet>_f.png lamps
(red: rear light, green: turn signal, blue: headlight).
"""

from dataclasses import dataclass

import numpy as np
from PIL import Image

from workshop.cars.drawn_images import rear_light


@dataclass
class Sheet:
    """Values between 0 and 1."""

    colour: np.ndarray  # (height, width, 3)
    roughness: np.ndarray
    metal: np.ndarray


def matte(colour, roughness):
    size = colour.shape[:2]
    return Sheet(colour, roughness * np.ones(size), np.zeros(size))


def write_images(name, car, source, destination):
    """source: folder of the original model."""
    folder = source / "textures"
    sheets = single_image_sheets(folder, car.model) if car.single_image else usual_sheets(folder, car)
    for part, sheet in sheets.items():
        file = destination / f"{name}_{part}"
        _image(sheet.colour).save(f"{file}_c.png")
        _image(sheet.roughness, sheet.metal, 0 * sheet.roughness).save(f"{file}_p.png")
        if part in ("interior", "lights"):
            lamp_mask(sheet.colour, car, only_lamps=part == "lights").save(f"{file}_f.png")


def _image(*channels):
    return Image.fromarray((np.clip(np.dstack(channels), 0, 1) * 255).astype("u1"))


def _open(file):
    return Image.open(file).convert("RGB")


def _values(image):
    return np.asarray(image, float) / 255


def _patched(image, patches):
    for patch in patches:
        left, top, right, bottom = (
            int(round(share * size)) for share, size in zip(patch.area, (image.width, image.height) * 2, strict=True)
        )
        image.paste(patch.draw(right - left, bottom - top), (left, top))
    return image


def _reflections(file, size):
    """How much each point of the original shines."""
    return np.asarray(_open(file).resize(size), float).mean(2) / 255


# ---------------------------------------------------------------- sheets
def single_image_sheets(folder, model):
    """The body, the interior and the wheels share the same photo."""
    colour = _values(_open(folder / f"{model}_diff.jpg"))
    interior = Sheet(
        np.clip(colour * 1.25, 0, 1),
        np.asarray(_open(folder / f"{model}_rough.png"), float)[..., 0] / 255,
        np.asarray(_open(folder / f"{model}_spec.png"), float)[..., 0] / 255,
    )
    return {"interior": interior, "tyre": matte(_values(_open(folder / f"{model}_tire_diff.png")) * 0.8, 0.9)}


def usual_sheets(folder, car):
    sheets = {
        "interior": interior_sheet(folder, car),
        "paint": paint_sheet(folder, car.model),
        "wheel": wheel_sheet(folder, car),
    }
    if car.rear_light_glasses:
        sheets["lights"] = matte(_values(rear_light(256, 256, car.rear_light_glasses)), 0.2)
    return sheets


def interior_sheet(folder, car):
    image = _patched(_open(folder / f"{car.model}_interior.png"), car.interior_patches)
    colour = _values(image)
    file = folder / f"{car.model}_interior_refl.png"
    shine = _reflections(file, image.size) if file.exists() else np.zeros(colour.shape[:2])
    return Sheet(colour, np.clip(0.78 - 0.55 * shine, 0.12, 1), np.clip(shine * 1.1 - 0.15, 0, 1))


def paint_sheet(folder, model):
    """Shades of the body, brought back to white: the game gives the colour. A tiny image holds nothing but a tint."""
    file = next(f for f in (folder / f"{model}_body_{tint}.png" for tint in ("white", "red")) if f.exists())
    shades = _values(_open(file))
    shades = shades / max(np.percentile(shades.max(2), 90), 0.05) if shades.shape[0] > 64 else np.ones((8, 8, 3))
    return matte(np.clip(shades, 0, 1), 0.3)


def wheel_sheet(folder, car):
    image = _patched(_open(folder / f"{car.model}_{car.wheel_image}.png"), car.wheel_patches)
    shine = _reflections(folder / f"{car.model}_{car.wheel_image}_refl.png", image.size)
    return Sheet(_values(image), np.clip(0.88 - 0.6 * shine, 0.2, 1), np.clip(shine * 1.2 - 0.1, 0, 1))


# ---------------------------------------------------------------- lamps
def lamp_mask(colour, car, only_lamps):
    """Which lamp each point belongs to, by its place and its colour. only_lamps: the sheet shows nothing else."""
    height, width = colour.shape[:2]
    x, y = np.meshgrid((np.arange(width) + 0.5) / width, (np.arange(height) + 0.5) / height)

    def within(areas):
        inside = np.zeros((height, width), bool)
        for left, top, right, bottom in areas:
            inside |= (x >= left) & (x <= right) & (y >= top) & (y <= bottom)
        return inside

    rear = np.ones((height, width), bool) if only_lamps else within(car.red_lights)
    red, green, blue = np.moveaxis(colour, 2, 0)
    orange = (red > 0.3) & (green >= 0.28 * red) & (green < 0.75 * red) & (blue < 0.45 * red)
    return _image(
        rear & (red > 0.16) & (green < 0.45 * red) & ~orange,
        orange & (rear | within(car.amber_lights)),
        within(() if only_lamps else car.headlights) & (colour.mean(2) > 0.35),
    )
