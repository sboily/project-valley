"""What is painted on the ground around the route: distant roads, paths, car parks, water, and everything that is
paved.
"""

import numpy as np
import shapely

from workshop.geometry.open_street_map import elements, lambert93
from workshop.road import graph, topography
from workshop.shapes.polygons import cut_along_grid, polygons_of
from workshop.shapes.polylines import runs

PATH_WIDTHS = {"Route empierrée": 3.0, "Chemin": 2.3, "Sentier": 1.0}  # by nature in BD TOPO (m)
ON_GROUND = ("0", "Gué ou radier")  # values of position_par_rapport_au_sol


class Layer:
    """Shapes of one kind: polygons, or lines with their widths (m)."""

    def __init__(self, shapes, widths=None):
        self.shapes, self.widths = shapes, widths
        self.tree = shapely.STRtree(shapes)

    def __len__(self):
        return len(self.shapes)

    def paint(self, canvas, holes=True):
        """Paints what touches the canvas; holes: False to fill the holes of the polygons too."""
        for n in self.tree.query(canvas.zone):
            if self.widths is None:
                canvas.fill(self.shapes[n], holes)
            else:
                canvas.stroke(self.shapes[n], self.widths[n])


class Surroundings:
    """Layers to paint.

    `streets`, `paths` and `car_parks`: those that the game does not build; `streams`; `lakes`: the rivers too; `hard`:
    every paved surface that the game builds, and the clearings.
    """

    def __init__(self, route, paving, waters, clearings=()):
        """clearings: other outlines where nothing grows."""
        (streets, street_widths), (paths, path_widths) = _distant_ways(route)
        self.streets, self.paths = Layer(streets, street_widths), Layer(paths, path_widths)
        self.car_parks = Layer(_distant_car_parks(route.car_parks.processed))
        self.lakes = Layer(polygons_of(waters.surface))
        beds = [float(2 * stream.half_width.mean()) + 0.8 for stream in waters.streams]
        self.streams = Layer([shapely.LineString(stream.points) for stream in waters.streams], beds)
        self.hard = Layer([*_paved(route, paving), *clearings])

    def __str__(self):
        return ", ".join(f"{len(layer)} {name.replace('_', ' ')}" for name, layer in vars(self).items())


def _distant_ways(route):
    """Lines and widths of the streets the game does not build, then those of the paths."""
    streets, paths = ([], []), ([], [])
    for tags, geometry in topography.read_features("troncon_de_route"):
        line = np.array(geometry["coordinates"])[:, :2]
        if len(line) < 2 or tags.get("position_par_rapport_au_sol", "0") not in ON_GROUND:
            continue
        if width := PATH_WIDTHS.get(tags["nature"]):
            kind = paths
        elif tags["nature"] in topography.DRIVABLE and route.axis_tree.query(line)[0].min() > graph.REACH - 5:
            kind, width = streets, topography.number(tags.get("largeur_de_chaussee"), 3.2) + 0.4
        else:
            continue
        kind[0].append(shapely.LineString(line))
        kind[1].append(width)
    return streets, paths


def _distant_car_parks(built):
    """Outlines of the car parks of OpenStreetMap; built: identifiers of those that the game builds."""
    lines = {}
    for element in elements("surroundings"):  # the files overlap
        tags = element.get("tags", {})
        if element["type"] != "way" or element["id"] in built or tags.get("amenity") != "parking":
            continue
        if len(element.get("geometry", [])) > 3 and "underground" not in tags.get("parking", ""):
            lines.setdefault(element["id"], element["geometry"])
    return [p for line in lines.values() for p in polygons_of(shapely.Polygon(lambert93(line)).buffer(0))]


def _paved(route, paving):
    """Roads, streets, pavements, islands, bridges and the dam: nothing grows there."""
    surfaces = paving.main_road, paving.streets_and_car_parks, paving.pavements, paving.kerbs
    paved = [piece for surface in surfaces for polygon in polygons_of(surface) for piece in cut_along_grid(polygon)]
    for street in route.streets:
        if street.level > 0:
            line = shapely.LineString(street.points[:, :2])
            paved.append(line.buffer(street.half_width + 1.2, cap_style="flat"))
    for start, end in runs(route.on_bridge):
        if end - start > 1:
            line = shapely.LineString(route.axis[max(start - 1, 0) : end + 1])
            paved.append(line.buffer(float(route.half_width[start:end].max()) + 1.2, cap_style="flat"))
    paved += [island for island, _ in paving.islands]
    return paved + [piece for p in polygons_of(route.dam.concrete.buffer(1.0)) for piece in cut_along_grid(p)]
