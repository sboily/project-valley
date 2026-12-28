"""Grain of the materials of the cockpits: images that repeat.

Leather, fabric, alcantara and grained plastic hold their relief (red and green: slope; blue: height), the carbon its
weave.
"""

import bpy
import numpy as np

from workshop import godot_import

SIZE = 512  # pixels


class Grain:
    """Random patterns that join at the edges of the image. The order of the draws matters."""

    def __init__(self):
        self.random = np.random.default_rng(7)
        self.y, self.x = np.mgrid[0:SIZE, 0:SIZE] / SIZE

    def cells(self, count, disorder=0.9):
        """Distances to the nearest and to the second nearest of count x count points."""
        grid = np.stack(np.meshgrid(np.arange(count), np.arange(count)), -1)
        points = (grid + 0.5 + (self.random.random((count, count, 2)) - 0.5) * disorder) / count
        nearest = np.full((SIZE, SIZE), 9.0)
        second = nearest.copy()
        row, column = (self.y * count).astype(int), (self.x * count).astype(int)
        for down in (-2, -1, 0, 1, 2):
            for across in (-2, -1, 0, 1, 2):
                point = points[(row + down) % count, (column + across) % count]
                dx = (self.x - point[..., 0] + 0.5) % 1 - 0.5
                dy = (self.y - point[..., 1] + 0.5) % 1 - 0.5
                distance = np.hypot(dx, dy) * count
                second = np.minimum(second, np.maximum(nearest, distance))
                nearest = np.minimum(nearest, distance)
        return nearest, second

    def noise(self, waves):
        """Noise whose bumps repeat about this many times across the image."""
        f = np.fft.fftfreq(SIZE) * SIZE
        radius = np.hypot(*np.meshgrid(f, f))
        band = np.exp(-(((radius - waves) / (waves * 0.45)) ** 2))
        values = np.fft.ifft2(np.fft.fft2(self.random.normal(size=(SIZE, SIZE))) * band).real
        return values / values.std()

    def leather(self):
        nearest, second = self.cells(26)
        return np.clip((second - nearest) * 2.6, 0, 1) ** 0.6 + 0.05 * self.noise(60)

    def plastic(self):
        nearest, second = self.cells(64, 0.7)
        return np.clip((second - nearest) * 2.2, 0, 1) ** 0.8

    def fabric(self):
        """Threads that pass over and under each other."""
        x, y = self.x * 40, self.y * 40

        def thread(across, along):
            round_ = np.sqrt(np.clip(np.sin(np.pi * (across % 1)), 0, 1))
            return round_ * (0.7 + 0.3 * np.sin(np.pi * (along % 1)))

        over = (x.astype(int) + y.astype(int)) % 2 == 0
        return np.where(over, thread(y, x), thread(x, y)) + 0.06 * self.noise(90)

    def velvet(self):
        return self.noise(70) * 0.5 + self.noise(25) * 0.35

    def carbon(self):
        """Weave of two by two; not a relief: the slope and the brightness of the bundles."""
        x, y = self.x * 16, self.y * 16
        lying = (x.astype(int) - y.astype(int)) % 4 < 2
        u, v = x % 1, y % 1
        return np.dstack(
            [
                np.where(lying, 0.5, 0.5 + 0.33 * np.cos(np.pi * u) * -1),
                np.where(lying, 0.5 + 0.33 * np.cos(np.pi * v) * -1, 0.5),
                np.where(
                    lying,
                    0.62 + 0.10 * np.sin(np.pi * v) + 0.05 * np.sin(u * 40),
                    0.30 + 0.10 * np.sin(np.pi * u) + 0.05 * np.sin(v * 40),
                ),
            ]
        )


def relief(height, strength):
    """Slopes and height of a surface, as colours."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * SIZE * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * SIZE * strength
    length = np.sqrt(1 + dx * dx + dy * dy)
    level = (height - height.min()) / np.ptp(height)
    return np.dstack([-dx / length * 0.5 + 0.5, dy / length * 0.5 + 0.5, level])


def write_grains(folder):
    grain = Grain()
    images = {
        "leather": relief(grain.leather(), 0.0045),
        "plastic": relief(grain.plastic(), 0.0022),
        "fabric": relief(grain.fabric(), 0.0045),
        "velvet": relief(grain.velvet(), 0.0016),
        "carbon": grain.carbon(),
    }
    for name, colours in images.items():
        file = folder / f"{name}.png"
        image = bpy.data.images.new(name, SIZE, SIZE)
        image.colorspace_settings.name = "Non-Color"
        image.pixels.foreach_set(np.dstack([colours[::-1], np.ones((SIZE, SIZE))]).astype("f4").ravel())
        image.filepath_raw = str(file)
        image.file_format = "PNG"
        image.save()
        godot_import.compressed_texture(file)
