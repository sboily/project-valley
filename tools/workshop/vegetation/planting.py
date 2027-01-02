"""Trees, bushes, rocks and grass of all the tiles around the route, and the images laid on their ground.

Each tile has its own process, its own random generator, and writes its own files.
"""

import shutil
from dataclasses import dataclass

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.frame import TILE, tile_corner
from workshop.gardens import parks
from workshop.geometry.workers import share_out
from workshop.paths import ASSETS, BRANCH, TEXTURES
from workshop.relief import fine_relief, survey
from workshop.relief.mountains import Mountains
from workshop.road import model
from workshop.vegetation.bushes import plant_bushes
from workshop.vegetation.grass import sow_grass
from workshop.vegetation.plot import Planted, Plot
from workshop.vegetation.rocks import scatter_rocks
from workshop.vegetation.surroundings import Surroundings
from workshop.vegetation.trees import NEAR, plant_far_trees, plant_trees

KINDS = ("trees", "grass", "bushes", "rocks")  # folders of the game, and extensions of their files
GRASS_REACH = 45  # distance to the route up to which a tile has grass (m)
PROCESSES = 14
DAM_BANKS = 14  # around the dam, the ground is rebuilt up to this distance (m)


@dataclass
class Gardens:
    """Vegetation of the villages surveyed up close."""

    zone: shapely.Geometry  # where it replaces any other
    trees: np.ndarray  # (n, 4): place, height, radius of the crown (m)
    hedges: np.ndarray  # (n, 3): place, height (m)


@dataclass
class Scenery:
    """What all the tiles to plant share."""

    relief: survey.Relief
    route: model.Route
    mountains: Mountains
    surroundings: Surroundings
    gardens: Gardens
    outlines: list  # of all the buildings
    flower_beds: list  # see geometry/pavings.py

    def __post_init__(self):
        route = self.route
        self.building_tree = shapely.STRtree(self.outlines)
        self.with_verge = ~route.in_tunnel & ~route.on_bridge  # parts of the route with grass on both sides
        self.open_air = np.flatnonzero(~route.in_tunnel)
        self.open_air_tree = cKDTree(route.axis[self.open_air])
        self.dam_zone = route.dam.zone.buffer(DAM_BANKS)

    def plant(self, tile):
        """Writes the images and the plants of a tile; returns the numbers of trees, tufts of grass, bushes and
        rocks.
        """
        name = f"{tile[0]}_{tile[1]}"
        plot = Plot(self, tile)
        plot.painted.save(TEXTURES / "control" / f"{name}.png")
        ground = self._ground(plot)
        fine_relief.write(TEXTURES / "relief" / f"{name}.png", fine_relief.shade(*ground))
        surveyed = self.mountains.trees(tile, self.building_tree) if self.mountains.covers(tile) else None
        distance = self.relief.distance_to_route[tile]
        if distance > NEAR:
            planted = [plant_far_trees(plot, surveyed)] if surveyed is not None and len(surveyed) else []
        else:
            roughness = ground.roughness()
            trees = plant_trees(plot, surveyed)
            # Keep surveyed trees. The gardens step selects those to replace along the paths.
            if not BRANCH:
                plot.tended = parks.tended_ground(tile)
            bushes, rocks = plant_bushes(plot), scatter_rocks(plot, roughness)
            grass = sow_grass(plot, roughness) if distance <= GRASS_REACH else Planted()
            planted = [trees, grass, bushes, rocks]
        for kind, result in zip(KINDS, planted, strict=False):
            if result.content is not None:
                (ASSETS / kind / f"{name}.{kind}").write_bytes(result.content)
        return [result.count for result in planted] + [0] * (len(KINDS) - len(planted))

    def _ground(self, plot):
        altitudes = self.relief.ground[self.relief.rank[plot.tile]]
        if not self.dam_zone.intersects(plot.zone):
            return fine_relief.surveyed_ground(plot.tile, altitudes)
        # the survey contains the dam: the terrain around it is put back
        west, south = tile_corner(plot.tile)
        cells = np.arange(survey.SIDE) * survey.CELL + survey.CELL / 2 - survey.MARGIN
        x, y = np.meshgrid(west + cells, south + TILE - cells)
        inside = shapely.contains_xy(self.dam_zone, x, y)
        altitudes = altitudes.copy()
        altitudes[inside] = self.route.ground(x[inside], y[inside])
        return fine_relief.coarse_ground(altitudes)


def plant_all(scenery, say):
    for kind in KINDS:
        shutil.rmtree(ASSETS / kind, ignore_errors=True)
        (ASSETS / kind).mkdir(parents=True)
    for kind in ("control", "relief"):
        (TEXTURES / kind).mkdir(parents=True, exist_ok=True)
    say("surroundings:", scenery.surroundings)
    counts = np.array(share_out(scenery.plant, scenery.relief.tiles, PROCESSES))
    trees, grass, bushes, rocks = counts.sum(0)
    say(f"trees: {trees}, tufts of grass: {grass}, bushes: {bushes}, rocks: {rocks}")
    if not BRANCH:
        fine_relief.write_region()
