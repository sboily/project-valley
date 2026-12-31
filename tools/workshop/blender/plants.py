"""Trees and bushes of Poly Haven photographed from all sides: the game shows these flat pictures instead of them.

See winter_plants.py for the same ones in winter.
"""

import math
from dataclasses import dataclass

import numpy as np

from workshop.blender import render_files
from workshop.blender.plant_models import cut_out_leaves, import_alone, world_vertices
from workshop.blender.studio import Studio, clear_objects

# model, name of the object in its file
TREES = [
    ("fir_tree_01", "fir_tree_01_a_LOD0"),
    ("fir_sapling_medium", "fir_sapling_medium_a_LOD0"),
    ("fir_sapling_medium", "fir_sapling_medium_b_LOD0"),
    ("pine_tree_01", "pine_tree_01_a_LOD0"),
    ("pine_tree_01", "pine_tree_01_c_LOD0"),
    ("jacaranda_tree", "jacaranda_tree_LOD0"),
    ("island_tree_01", "island_tree_01_LOD0"),
    ("island_tree_02", "island_tree_02_LOD0"),
]
BUSHES = [
    ("searsia_lucida", "searsia_lucida_a_LOD0"),
    ("searsia_lucida", "searsia_lucida_d_LOD0"),
    ("searsia_burchellii", "searsia_burchellii_medium_LOD0"),
    ("searsia_burchellii", "searsia_burchellii_small_LOD0"),
]
SAMPLES = 64
DISTANCE = 60  # of the camera (m)
LEAF, DOME = 0.45, 0.55  # weights in the normals: a crown is lit more as a rounded whole than leaf by leaf


@dataclass(frozen=True)
class Turn:
    """How a plant is photographed: number of angles, size of each picture (pixels), reach of the shade (m)."""

    angles: int
    width: int
    height: int
    shade: float = 1.2  # m


TREE_TURN = Turn(16, 512, 1024)
BUSH_TURN = Turn(8, 256, 512)


@dataclass
class Bounds:
    """Upright cylinder that holds a plant (m)."""

    foot: np.ndarray  # middle of the trunk
    bottom: float
    height: float
    radius: float

    @classmethod
    def of(cls, plant):
        vertices = world_vertices(plant)
        x, y, z = vertices.T
        foot = vertices[z < z.min() + 0.02 * np.ptp(z)].mean(0)
        return cls(foot, z.min(), np.ptp(z), np.percentile(np.hypot(x - foot[0], y - foot[1]), 99.7))

    @property
    def half_width(self):
        """Of the picture, which is twice as high as it is wide."""
        return max(2 * self.radius, self.height / 2) * 1.03

    @property
    def size(self):
        return np.array([self.half_width / self.height, self.height, self.radius])


def _aim(camera, bounds, angle):
    camera.location = (
        bounds.foot[0] + DISTANCE * math.cos(angle),
        bounds.foot[1] + DISTANCE * math.sin(angle),
        bounds.bottom + bounds.half_width,
    )
    camera.rotation_euler = (math.pi / 2, 0, angle + math.pi / 2)


def _toward_camera(normals, angle):
    """From the frame of the scene to that of the picture: right, up, towards the camera."""
    toward = np.array([math.cos(angle), math.sin(angle), 0])
    right = np.array([-toward[1], toward[0], 0])
    return np.dstack([normals @ right, normals[..., 2], normals @ toward])


def _dome(bounds, height, width):
    """Normals of a rounded crown that would fill the picture."""
    row, column = np.mgrid[0:height, 0:width]
    across = (column + 0.5) / width * 2 - 1
    up = (height - row) / height * 2 * bounds.half_width / bounds.height
    dome = np.dstack(
        [across * bounds.half_width / (2 * bounds.radius) * 1.6, (up - 0.55) * 1.1, np.full_like(across, 0.75)]
    )
    dome /= np.linalg.norm(dome, axis=2, keepdims=True)
    return dome


def _normals(picture, angle, dome):
    normals = _toward_camera(picture.normals / picture.full_opacity()[..., None], angle)
    normals = normals / np.maximum(np.linalg.norm(normals, axis=2, keepdims=True), 1e-3)
    normals = np.where(normals[..., 2:] < 0, -normals, normals)  # leaves are seen from both sides
    normals = LEAF * normals + DOME * dome
    normals /= np.linalg.norm(normals, axis=2, keepdims=True)
    return normals.astype("f4")


def _colour(picture):
    """Darker where little of the sky is seen, in the heart of the crown."""
    opacity = picture.full_opacity()
    light = 0.35 + 0.65 * np.clip(picture.light / opacity, 0, 1)
    colour = picture.colour / opacity[..., None] * light[..., None]
    return np.dstack([colour, np.clip(picture.opacity, 0, 1)]).astype("f4")


def snow_share(picture):
    """What the materials of winter_plants.py say by emitting light."""
    return (np.clip(picture.emission / picture.full_opacity(), 0, 1) * 255).round().astype("u1")


def turn_around(bounds, turn, name, snow):
    """One picture per angle, taken by turning around the plant. `snow`: with the light that the materials emit."""
    studio = Studio(turn.width, turn.height, SAMPLES, emission=snow)
    studio.camera.data.ortho_scale = 2 * bounds.half_width
    studio.scene.world.light_settings.distance = turn.shade
    for k in range(turn.angles):
        angle = k * 2 * math.pi / turn.angles
        _aim(studio.camera, bounds, angle)
        yield angle, studio.shoot(f"tmp_{name}")


def photograph(name, bounds, turn, snow=False):
    dome = _dome(bounds, turn.height, turn.width)
    colours, normals, snows = [], [], []
    for angle, picture in turn_around(bounds, turn, name, snow):
        colours.append(_colour(picture))
        normals.append(_normals(picture, angle, dome))
        if snow:
            snows.append(snow_share(picture))
    views = render_files.PlantViews(
        bounds.size, np.stack(colours), np.stack(normals), np.stack(snows) if snow else None
    )
    views.save(name)
    print("DONE", name, f"H {bounds.height:.1f} m, R {bounds.radius:.1f} m")


def render_tree(k):
    clear_objects()
    tree = import_alone(*TREES[k])
    cut_out_leaves(0.2)
    photograph(f"tree_{k}", Bounds.of(tree), TREE_TURN)


def render_bush(k):
    clear_objects()
    bush = import_alone(*BUSHES[k])
    cut_out_leaves(0.33)
    photograph(f"bush_{k}", Bounds.of(bush), BUSH_TURN)
