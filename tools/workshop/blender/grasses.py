"""Bands of grass 1 m wide and 50 cm high, seen from the side and slightly from above: scattered, they make a meadow."""

import math
from dataclasses import dataclass

import bpy
import numpy as np
from mathutils import Matrix

from workshop.blender import render_files
from workshop.blender.materials import principled
from workshop.blender.plant_models import cut_out_leaves, import_meshes, world_vertices
from workshop.blender.studio import Studio, clear_objects

TILT = math.radians(24)  # of the camera, as from a car: the foot of the tufts looks rounded
STEM, PETAL, HEART = range(3)  # materials of a flower
TURN = 6.283  # rad

# families of tufts, by names of their objects; see load_tufts()
SHORT = ("large_a", "large_b", "large_c", "mid_a", "mid_b", "mid_c", "small_a")  # of grass_medium_01
TALL = ("tall_a", "tall_b", "tall_c")  # of grass_medium_01
MEDIUM = ("a", "b", "c", "d", "e")  # of grass_medium_02


@dataclass(frozen=True)
class Tufts:
    """How many copies of each tuft of a family, and between which scales."""

    count: int
    smallest: float
    biggest: float


@dataclass(frozen=True)
class Flower:
    petal: tuple  # red, green, blue
    heart: tuple


@dataclass(frozen=True)
class Flowers:
    count: int
    petals: int  # per flower
    radius: tuple  # smallest, biggest (m)
    height: tuple  # smallest, biggest (m)
    kinds: tuple  # of Flower
    shares: tuple | None = None  # chance of each kind


@dataclass(frozen=True)
class Band:
    short: Tufts
    medium: Tufts
    tall: Tufts | None = None
    ears: int = 0  # grass gone to seed
    flowers: Flowers | None = None
    broad_leaves: tuple = ()  # model, copies of each of its plants, biggest scale
    clumps: int = 4  # with more, they stand closer together


YELLOW_FLOWERS = Flowers(26, 9, (0.012, 0.02), (0.14, 0.36), (Flower((0.75, 0.50, 0.012), (0.55, 0.28, 0.01)),))
MIXED_FLOWERS = Flowers(
    28,
    10,
    (0.011, 0.019),
    (0.14, 0.38),
    (
        Flower((0.72, 0.72, 0.68), (0.62, 0.40, 0.02)),
        Flower((0.42, 0.10, 0.45), (0.25, 0.05, 0.2)),
        Flower((0.62, 0.16, 0.36), (0.5, 0.3, 0.1)),
        Flower((0.12, 0.13, 0.55), (0.3, 0.3, 0.4)),
    ),
    (0.42, 0.24, 0.22, 0.12),
)
BROAD_LEAVES = (("dandelion_01", 3, 1.0), ("weed_plant_02", 3, 0.9), ("nettle_plant", 2, 0.55))
BANDS = [
    Band(Tufts(8, 0.8, 1.15), Tufts(5, 0.7, 1.0)),
    Band(Tufts(6, 0.8, 1.1), Tufts(9, 0.8, 1.15)),
    Band(Tufts(4, 0.9, 1.2), Tufts(9, 0.9, 1.25), Tufts(16, 1.0, 1.45), clumps=6),
    Band(Tufts(4, 0.8, 1.1), Tufts(7, 0.8, 1.15), Tufts(14, 1.0, 1.35), ears=34, clumps=5),
    Band(Tufts(5, 0.8, 1.1), Tufts(7, 0.75, 1.1), flowers=YELLOW_FLOWERS),
    Band(Tufts(5, 0.8, 1.1), Tufts(7, 0.75, 1.1), flowers=MIXED_FLOWERS),
    Band(Tufts(4, 0.8, 1.1), Tufts(5, 0.8, 1.15), broad_leaves=BROAD_LEAVES),
    Band(Tufts(8, 0.8, 1.15), Tufts(5, 0.7, 1.0)),
]


class Facets:
    """Flat polygons, each with the rank of its material."""

    def __init__(self):
        self.vertices, self.faces, self.materials = [], [], []

    def add(self, corners, material):
        first = len(self.vertices)
        self.vertices += corners
        self.faces.append(tuple(range(first, first + len(corners))))
        self.materials.append(material)


def _direction(angle):
    return np.array([math.cos(angle), math.sin(angle), 0])


def _flower(petals, radius, height, random):
    """Stem, petals and heart."""
    facets = Facets()
    lean = _direction(random.uniform(0, 6.28)) * random.uniform(0.0, 0.12) * height
    top = lean + [0, 0, height]
    for angle in (0, 1.57):
        side = _direction(angle) * 0.0016
        facets.add([-side, side, lean + side + [0, 0, height], lean - side + [0, 0, height]], STEM)
    axis = np.array([random.uniform(-0.5, 0.5), -random.uniform(0.3, 0.9), 1.0])  # turned towards the camera
    axis /= np.linalg.norm(axis)
    e1 = np.cross(axis, [0, 0, 1.0])
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(axis, e1)
    half_width = radius * math.sin(math.pi / petals) * 0.95
    for k in range(petals):
        angle = TURN * k / petals
        out = e1 * math.cos(angle) + e2 * math.sin(angle)
        across = np.cross(axis, out)
        wide = top + out * radius * 0.7
        corners = [
            top + out * radius * 0.2,
            wide - across * half_width + axis * radius * 0.15,
            top + out * radius + axis * radius * 0.2,
            wide + across * half_width + axis * radius * 0.15,
        ]
        facets.add(corners, PETAL)
    heart = [e1 * math.cos(angle) + e2 * math.sin(angle) for angle in np.arange(8) * 0.7854]
    facets.add([top + axis * radius * 0.1 + out * radius * 0.28 for out in heart], HEART)
    return facets


def _ear(height, random):
    """Grass gone to seed: straw stem (material 0) and ear of small grains (1)."""
    facets = Facets()
    lean = _direction(random.uniform(0, 6.28)) * random.uniform(0.05, 0.3) * height

    def stem(t):
        return lean * t * t + np.array([0, 0, height * t])

    for t in np.linspace(0, 0.9, 7):
        for angle in (0, 1.57):
            side = _direction(angle) * 0.0012
            facets.add([stem(t) - side, stem(t) + side, stem(t + 0.13) + side, stem(t + 0.13) - side], 0)
    for t in np.linspace(0.74, 1.0, 22):
        out = _direction(random.uniform(0, 6.28)) * random.uniform(0.006, 0.014) * (1.25 - t) * 3
        up = np.array([0, 0, 0.016])
        side = np.cross(out, up)
        side *= 0.003 / max(np.linalg.norm(side), 1e-9)
        grain = stem(t)
        facets.add([grain, grain + out + up * 0.5 + side, grain + out + up * 1.4, grain + out + up * 0.5 - side], 1)
    return facets


STRAW, GRAIN = (0.20, 0.19, 0.07), (0.30, 0.23, 0.11)
GREEN_STEM = (0.05, 0.10, 0.02)


def _plain(colour):
    material = bpy.data.materials.new("f")
    surface = principled(material)
    surface.inputs["Roughness"].default_value = 1
    surface.inputs["Specular IOR Level"].default_value = 0
    surface.inputs["Base Color"].default_value = (*colour, 1)
    return material


def load_tufts(model):
    """The plants of a model by the end of their name, standing at the origin, hidden: only their copies are seen."""
    tufts = {}
    for thing in import_meshes(model):
        vertices = world_vertices(thing)
        thing.data.transform(thing.matrix_world)
        thing.matrix_world = Matrix.Identity(4)
        centre = (vertices.min(0) + vertices.max(0)) / 2
        thing.data.transform(Matrix.Translation((-centre[0], -centre[1], -vertices[:, 2].min())))
        thing.hide_render = True
        tufts[thing.name.replace("_LOD0", "").replace(model + "_", "")] = thing
    return tufts


class Meadow:
    """Several separate clumps of different sizes: a continuous band would look like a small hedge."""

    def __init__(self, clumps, random):
        self.random, self.clumps = random, clumps
        if clumps > 4:
            places = np.linspace(-0.34, 0.34, clumps)
        else:
            places = random.permutation(np.linspace(-0.35, 0.35, 6))[:clumps]
        self.places = places + random.uniform(-0.03, 0.03, clumps)
        self.sizes = random.uniform(0.6, 1.15, clumps)
        self.depths = random.uniform(-0.06, 0.06, clumps)
        self.spread = 0.055 if clumps > 4 else 0.036

    def _link(self, mesh, place):
        thing = bpy.data.objects.new(mesh.name, mesh)
        thing.location = place
        bpy.context.scene.collection.objects.link(thing)
        return thing

    def plant(self, tuft, tufts):
        """Copies of a tuft, smaller at the edge of the clumps."""
        random, spread = self.random, self.spread
        for _ in range(tufts.count):
            clump = random.integers(self.clumps)
            x = float(np.clip(self.places[clump] + random.normal(0, spread), -0.43, 0.43))
            edge = min(abs(x - self.places[clump]) / spread / 2, 1)
            scale = random.uniform(tufts.smallest, tufts.biggest) * self.sizes[clump] * (1.1 - 0.3 * edge)
            copy = self._link(tuft.data, (x, float(self.depths[clump] + random.normal(0, spread * 1.3)), -0.012))
            copy.rotation_euler = (random.normal(0, 0.08), random.normal(0, 0.08), random.uniform(0, 6.28))
            copy.scale = (scale, scale, scale)

    def plant_drawn(self, facets, colours):
        """A flower or an ear drawn facet by facet."""
        mesh = bpy.data.meshes.new("f")
        mesh.from_pydata([tuple(map(float, vertex)) for vertex in facets.vertices], [], facets.faces)
        for colour in colours:
            mesh.materials.append(_plain(colour))
        mesh.polygons.foreach_set("material_index", facets.materials)
        x = np.clip(self.random.choice(self.places) + self.random.normal(0, 0.06), -0.44, 0.44)
        self._link(mesh, (x, self.random.normal(0, 0.06), 0))

    def plant_ears(self, count):
        for _ in range(count):
            self.plant_drawn(_ear(self.random.uniform(0.3, 0.47), self.random), (STRAW, GRAIN))

    def plant_flowers(self, flowers):
        random = self.random
        for _ in range(flowers.count):
            kind = flowers.kinds[random.choice(len(flowers.kinds), p=flowers.shares) if flowers.shares else 0]
            size = random.uniform(*flowers.radius), random.uniform(*flowers.height)
            self.plant_drawn(_flower(flowers.petals, *size, random), (GREEN_STEM, kind.petal, kind.heart))

    def plant_broad_leaves(self, model, count, biggest):
        """Never higher than the picture."""
        for tuft in load_tufts(model).values():
            scale = min(biggest, 0.42 / max(np.ptp(world_vertices(tuft)[:, 2]), 0.01))
            self.plant(tuft, Tufts(count, 0.7 * scale, 1.0 * scale))


def _sow(meadow, band):
    first, second = load_tufts("grass_medium_01"), load_tufts("grass_medium_02")
    for tufts, names, wanted in ((first, SHORT, band.short), (second, MEDIUM, band.medium), (first, TALL, band.tall)):
        if wanted:
            for name in names:
                meadow.plant(tufts[name], wanted)
    meadow.plant_ears(band.ears)
    if band.flowers:
        meadow.plant_flowers(band.flowers)
    for leaves in band.broad_leaves:
        meadow.plant_broad_leaves(*leaves)


def render_grasses(k):
    clear_objects()
    studio = Studio(1024, 512, 128)
    band = BANDS[k]
    _sow(Meadow(band.clumps, np.random.default_rng(k + 11)), band)
    cut_out_leaves()
    camera = studio.camera
    camera.data.ortho_scale = 1.0
    camera.data.sensor_fit = "HORIZONTAL"
    height = 0.25 / math.cos(TILT) - 0.055 / math.cos(TILT) + 20 * math.sin(TILT)
    camera.location = (0, -20 * math.cos(TILT), height)
    camera.rotation_euler = (math.pi / 2 - TILT, 0, 0)
    picture = studio.shoot(f"tmp_grasses{k}")
    opacity, cover = picture.full_opacity(), np.clip(picture.opacity, 0, 1)
    colour = np.dstack([picture.colour / opacity[..., None], cover]).astype("f4")
    render_files.GrassBand(colour, (picture.light / opacity).astype("f4")).save(f"grasses_{k}")
    print("DONE grasses", k, f"cover {cover.mean():.2f}")
