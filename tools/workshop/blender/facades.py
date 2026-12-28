"""Facades of four styles, built block by block then photographed: 4 windows across and 4 floors high, to be repeated.

x goes to the right, z up; y = 0 is the face of the wall, and what sticks out of it has a negative y.
"""

import math
from dataclasses import dataclass

import bpy
import numpy as np

from workshop.blender import render_files
from workshop.blender.materials import principled
from workshop.blender.render_files import FRAME, GLASS, SHUTTER
from workshop.blender.studio import Studio, clear_objects
from workshop.paths import FREE_ASSETS

WIDTH, HEIGHT = 12.8, 12.0  # of the picture (m)
COLUMNS, FLOORS = 4, 4
BAY, FLOOR = WIDTH / COLUMNS, HEIGHT / FLOORS  # m


# ---------------------------------------------------------------- materials
def _matt(name, kind):
    """`kind`: number that the picture remembers, see render_files.py."""
    material = bpy.data.materials.new(name)
    material.pass_index = kind
    surface = principled(material)
    surface.inputs["Roughness"].default_value = 1
    surface.inputs["Specular IOR Level"].default_value = 0
    return material, surface


def _plain(name, colour, kind):
    material, surface = _matt(name, kind)
    surface.inputs["Base Color"].default_value = (*colour, 1)
    return material


def _photo(name, surface_name, size, tint=None, kind=0):
    """Photo of a material of data/assets/surfaces, `size` metres wide, with its relief."""
    material, surface = _matt(name, kind)
    nodes, links = material.node_tree.nodes, material.node_tree.links
    place = nodes.new("ShaderNodeTexCoord")
    scale = nodes.new("ShaderNodeMapping")
    scale.inputs["Scale"].default_value = (1 / size,) * 3
    links.new(place.outputs["Object"], scale.inputs[0])

    def picture(file):
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(str(FREE_ASSETS / "surfaces" / surface_name / f"{file}.jpg"))
        node.projection = "BOX"
        node.projection_blend = 0.1
        links.new(scale.outputs[0], node.inputs[0])
        return node

    colour = picture("diff").outputs[0]
    if tint:
        product = nodes.new("ShaderNodeMix")
        product.data_type = "RGBA"
        product.blend_type = "MULTIPLY"
        product.inputs[0].default_value = 1
        links.new(colour, product.inputs[6])
        product.inputs[7].default_value = (*tint, 1)
        colour = product.outputs[2]
    links.new(colour, surface.inputs["Base Color"])
    bumps = nodes.new("ShaderNodeBump")
    bumps.inputs["Strength"].default_value = 0.6
    bumps.inputs["Distance"].default_value = 0.02
    relief = picture("disp")
    relief.image.colorspace_settings.name = "Non-Color"
    links.new(relief.outputs[0], bumps.inputs["Height"])
    links.new(bumps.outputs[0], surface.inputs["Normal"])
    return material


class _Palette:
    def __init__(self):
        self.roughcast = _photo("render", "painted_plaster_wall", 2.4, (1.2, 1.24, 1.2))
        self.concrete = _photo("concrete", "painted_plaster_wall", 3.0, (0.86, 0.92, 0.95))
        self.stone = _photo("stone", "castle_wall_slates", 2.6)
        self.wood = _photo("wood", "brown_planks_03", 1.6)
        self.sill = _photo("sill", "painted_plaster_wall", 1.5, (1.05, 1.08, 1.02))
        self.shutter = _photo("shutter", "weathered_brown_planks", 1.1, kind=SHUTTER)
        self.roller_shutter = _plain("roller shutter", (0.3, 0.3, 0.29), SHUTTER)
        dark_glass = ((0.012, 0.016, 0.02), (0.02, 0.026, 0.034), (0.035, 0.033, 0.03))
        self.panes = [_plain("pane", colour, GLASS) for colour in dark_glass]
        self.curtains = [_plain("curtain", colour, GLASS) for colour in ((0.42, 0.4, 0.36), (0.3, 0.28, 0.25))]
        self.light_frame = _plain("frame", (0.78, 0.77, 0.74), FRAME)
        self.dark_frame = _plain("dark", (0.09, 0.09, 0.1), FRAME)
        self.iron = _plain("iron", (0.03, 0.03, 0.033), FRAME)
        self.blind = _plain("blind", (0.6, 0.59, 0.56), FRAME)


# ---------------------------------------------------------------- blocks
def _block(across, up, depth, material):
    """Each side: from, to."""
    mesh = bpy.data.meshes.new("c")
    corners = [(x, y, z) for z in up for y in depth for x in across]
    mesh.from_pydata(corners, [], [(0, 1, 5, 4), (1, 3, 7, 5), (3, 2, 6, 7), (2, 0, 4, 6), (4, 5, 7, 6), (2, 3, 1, 0)])
    mesh.materials.append(material)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("c", mesh))


@dataclass(frozen=True)
class Window:
    width: float
    height: float
    sill: float  # height above the floor


WINDOWS = {
    "house": Window(1.15, 1.35, 0.92),
    "chalet": Window(1.2, 1.2, 0.95),
    "old": Window(1.12, 2.0, 0.45),
    "modern": Window(1.9, 1.45, 0.9),
}
BALCONY_DOOR = Window(1.9, 2.2, 0.12)


class Bay:
    """One window and the wall around it, on one floor. The order of the random draws must not change."""

    def __init__(self, style, column, floor, palette):
        self.style, self.palette = style, palette
        self.column, self.floor = column % COLUMNS, floor
        self.random = np.random.default_rng(self.column * 31 + floor * 7 + (7 if style == "modern" else 6))
        self.has_balcony = style == "modern" and column % 2 == 0
        self.window = BALCONY_DOOR if self.has_balcony else WINDOWS[style]
        self.centre, self.ground = (column + 0.5) * BAY, floor * FLOOR
        self.edges = self.centre - BAY / 2, self.centre + BAY / 2
        self.left, self.right = self.centre - self.window.width / 2, self.centre + self.window.width / 2
        self.bottom = self.ground + self.window.sill
        self.top = self.ground + self.window.sill + self.window.height

    def _wall_material(self):
        palette = self.palette
        if self.style == "chalet":
            return palette.stone if self.floor == 0 else palette.wood
        if self.style == "modern" and self.column not in (0, 2):
            return palette.concrete
        return palette.roughcast

    def _build_wall(self):
        wall, storey, within = self._wall_material(), (self.ground, self.ground + FLOOR), (self.left, self.right)
        _block((self.edges[0], self.left), storey, (0, 0.3), wall)
        _block((self.right, self.edges[1]), storey, (0, 0.3), wall)
        _block(within, (self.ground, self.bottom), (0, 0.3), wall)
        _block(within, (self.top, self.ground + FLOOR), (0, 0.3), wall)

    def _build_window(self):
        random, left, right, bottom, top = self.random, self.left, self.right, self.bottom, self.top
        panes, curtains = self.palette.panes, self.palette.curtains
        _block((left - 0.01, right + 0.01), (bottom, top), (0.2, 0.24), panes[random.integers(3)])
        chance = random.random()
        if chance < 0.55:
            width = self.window.width * random.uniform(0.18, 0.3)
            _block((left, left + width), (bottom, top), (0.185, 0.19), curtains[random.integers(2)])
            _block((right - width, right), (bottom, top), (0.185, 0.19), curtains[random.integers(2)])
        elif chance < 0.7:
            _block((left, right), (bottom + self.window.height * 0.4, top), (0.185, 0.19), curtains[1])
        frame = self.palette.dark_frame if self.style == "modern" else self.palette.light_frame
        _block((left, left + 0.06), (bottom, top), (0.12, 0.2), frame)
        _block((right - 0.06, right), (bottom, top), (0.12, 0.2), frame)
        _block((left, right), (bottom, bottom + 0.07), (0.12, 0.2), frame)
        _block((left, right), (top - 0.06, top), (0.12, 0.2), frame)
        _block((self.centre - 0.045, self.centre + 0.045), (bottom, top), (0.12, 0.2), frame)
        if self.style != "modern":
            rows = 3 if self.window.height < 1.6 else 4
            for row in range(1, rows):
                bar = bottom + self.window.height * row / rows
                _block((left, right), (bar - 0.015, bar + 0.015), (0.14, 0.19), frame)
        _block((left - 0.1, right + 0.1), (bottom - 0.09, bottom), (-0.09, 0.15), self.palette.sill)

    def _add_shutters(self):
        """House and chalet: two wooden panels, sometimes closed."""
        if self.style == "house":
            self.random.random()  # once chose their colour: still drawn, for the sake of the next one
        closed = self.random.random() < 0.13
        half = self.window.width / 2
        if closed:
            panels = (self.centre - half, self.centre), (self.centre, self.centre + half)
            depth, batten_depth = (0.02, 0.06), (0, -0.04)
        else:
            panels = (self.left - half - 0.02, self.left - 0.02), (self.right + 0.02, self.right + half + 0.02)
            depth, batten_depth = (-0.05, -0.012), (-0.075, -0.04)
        for start, end in panels:
            _block((start + 0.01, end - 0.01), (self.bottom, self.top), depth, self.palette.shutter)
            for place in (0.18, 0.8):
                batten = self.bottom + self.window.height * place
                _block((start + 0.03, end - 0.03), (batten, batten + 0.09), batten_depth, self.palette.shutter)

    def _add_old_details(self):
        """Stone surround, iron railing and cornice; the roller shutter is sometimes lowered."""
        left, right, bottom, top = self.left, self.right, self.bottom, self.top
        stone, iron = self.palette.sill, self.palette.iron
        _block((left - 0.17, left), (bottom - 0.05, top + 0.17), (-0.05, 0.1), stone)
        _block((right, right + 0.17), (bottom - 0.05, top + 0.17), (-0.05, 0.1), stone)
        _block((left - 0.17, right + 0.17), (top, top + 0.2), (-0.05, 0.1), stone)
        for x in np.linspace(left, right, 10):
            _block((x - 0.01, x + 0.01), (bottom, bottom + 0.9), (-0.02, 0), iron)
        _block((left, right), (bottom + 0.88, bottom + 0.93), (-0.03, 0.01), iron)
        _block(self.edges, (self.ground + FLOOR - 0.2, self.ground + FLOOR - 0.02), (-0.1, 0), stone)
        if self.random.random() < 0.35:
            lowered = bottom + self.window.height * self.random.uniform(0.0, 0.6)
            _block((left, right), (lowered, top), (0.05, 0.09), self.palette.roller_shutter)

    def _add_modern_details(self):
        """Blind, edge of the concrete floor, balcony."""
        if self.random.random() < 0.6:
            lowered = self.top - self.window.height * self.random.uniform(0.1, 0.7)
            _block((self.left, self.right), (lowered, self.top), (0.06, 0.1), self.palette.blind)
        _block(self.edges, (self.ground - 0.1, self.ground + 0.1), (-0.04, 0), self.palette.concrete)
        if not self.has_balcony:
            return
        start, end = self.edges
        _block((start + 0.12, end - 0.12), (self.ground - 0.05, self.ground + 0.12), (-0.25, 0), self.palette.concrete)
        iron = self.palette.iron
        for x in np.arange(start + 0.15, end - 0.14, 0.115):
            _block((x - 0.012, x + 0.012), (self.ground + 0.12, self.ground + 1.08), (-0.24, -0.215), iron)
        _block((start + 0.12, end - 0.12), (self.ground + 1.06, self.ground + 1.12), (-0.26, -0.2), iron)

    def build(self):
        self._build_wall()
        self._build_window()
        if self.style == "old":
            self._add_old_details()
        elif self.style == "modern":
            self._add_modern_details()
        else:
            self._add_shutters()


def render_facade(style):
    clear_objects()
    studio = Studio(2048, 1920, 96)
    palette = _Palette()
    for column in range(-1, COLUMNS + 1):  # one more on each side: their light and their shutters reach the picture
        for floor in range(FLOORS):
            Bay(style, column, floor, palette).build()
    camera = studio.camera
    camera.data.ortho_scale = WIDTH
    camera.data.sensor_fit = "HORIZONTAL"
    camera.location = (WIDTH / 2, -30, HEIGHT / 2)
    camera.rotation_euler = (math.pi / 2, 0, 0)
    picture = studio.shoot(f"tmp_facade_{style}")
    light = 0.3 + 0.7 * np.clip(picture.light, 0, 1)
    x, y, z = np.moveaxis(picture.normals, -1, 0)
    facade = render_files.Facade(
        colour=picture.colour * light[..., None],
        normals=np.dstack([x, z, -y]),
        kinds=picture.kinds,
        opacity=picture.opacity,
    )
    facade.save(f"facade_{style}")
    print("DONE facade", style, f"cover {picture.opacity.mean():.3f}")
