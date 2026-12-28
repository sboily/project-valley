"""Images computed by Blender, in data/renders/: written by renders.py, read by workshop/textures. NumPy only.

Colours are linear, between 0 and 1. The short keys of the .npz files are known to this module only.
"""

from dataclasses import dataclass

import numpy as np

from workshop.paths import RENDERS

TREES, BUSHES = 8, 4  # species
BARE_TREES = 5  # three broadleaves, two larches
SNOWY_TREES = 5  # firs and pines
GRASSES = 8
FACADES = ("house", "chalet", "old", "modern")
# kinds of material on the facades; 0: wall
GLASS, FRAME, SHUTTER = 1, 2, 3


@dataclass
class PlantViews:
    """A plant turned before the camera: the first dimension of each array is the angle."""

    size: np.ndarray  # half width of the pictures / height of the plant, height, radius (m)
    colour: np.ndarray | None = None  # red, green, blue, opacity
    normals: np.ndarray | None = None  # right, up, towards the camera
    snow: np.ndarray | None = None  # share of snow that can settle, 0 to 255

    def save(self, name):
        arrays = dict(c=self.colour, n=self.normals, size=self.size, m=self.snow)
        np.savez(RENDERS / f"{name}.npz", **{key: array for key, array in arrays.items() if array is not None})

    @classmethod
    def load(cls, name):
        with np.load(RENDERS / f"{name}.npz") as file:
            return cls(file["size"], *(file.get(key) for key in "cnm"))


def plant_size(name):
    with np.load(RENDERS / f"{name}.npz") as file:
        return file["size"]


def save_snow(name, snow, size):
    """The snow alone, for a plant whose colours are in another file."""
    np.savez_compressed(RENDERS / f"{name}.npz", m=snow, size=size)


@dataclass
class GrassBand:
    colour: np.ndarray  # red, green, blue, opacity
    light: np.ndarray  # share of the sky seen by each point

    def save(self, name):
        np.savez(RENDERS / f"{name}.npz", c=self.colour, ao=self.light)

    @classmethod
    def load(cls, name):
        with np.load(RENDERS / f"{name}.npz") as file:
            return cls(file["c"], file["ao"])


@dataclass
class Facade:
    colour: np.ndarray  # red, green, blue
    normals: np.ndarray  # right, up, out of the wall
    kinds: np.ndarray  # GLASS, FRAME, SHUTTER or 0
    opacity: np.ndarray

    def save(self, name):
        np.savez(RENDERS / f"{name}.npz", c=self.colour, n=self.normals, i=self.kinds, a=self.opacity)

    @classmethod
    def load(cls, name):
        with np.load(RENDERS / f"{name}.npz") as file:
            return cls(*(file[key] for key in "cnia"))
