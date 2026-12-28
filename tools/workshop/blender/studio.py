"""Camera without perspective and settings of Cycles, for pictures that become textures: colour, relief, light apart."""

from dataclasses import dataclass

import bpy
import numpy as np
import OpenImageIO

from workshop.paths import RENDERS


def clear_objects():
    for thing in list(bpy.data.objects):
        bpy.data.objects.remove(thing)


@dataclass
class Picture:
    """What Cycles computed, not divided by the opacity: an edge pixel is as dark as it is transparent."""

    colour: np.ndarray  # of the materials, without any light
    normals: np.ndarray  # in the frame of the scene
    light: np.ndarray  # share of the sky seen by each point
    opacity: np.ndarray
    kinds: np.ndarray  # number of the material
    emission: np.ndarray | None  # only if the studio was asked for it

    def full_opacity(self):
        """What the other pictures are divided by to undo the transparency of the edges."""
        return np.maximum(np.clip(self.opacity, 0, 1), 1e-3)


def _use_graphics_card(scene):
    preferences = bpy.context.preferences.addons["cycles"].preferences
    preferences.compute_device_type = "METAL"
    preferences.get_devices()
    for device in preferences.devices:
        device.use = device.type == "METAL"
    scene.cycles.device = "GPU"


def _read_layers(file):
    """The channels of an OpenEXR file with several parts, by name."""
    opened = OpenImageIO.ImageInput.open(str(file))
    channels = {}
    while True:
        names = opened.spec().channelnames
        pixels = opened.read_image("float")
        for rank, name in enumerate(names):
            channels[name] = pixels[:, :, rank]
        if not opened.seek_subimage(opened.current_subimage() + 1, 0):
            break
    opened.close()
    return channels


class Studio:
    """Transparent background; the camera is left to be aimed by the caller."""

    def __init__(self, width, height, samples, emission=False):
        self.scene = bpy.context.scene
        render, cycles = self.scene.render, self.scene.cycles
        render.engine = "CYCLES"
        _use_graphics_card(self.scene)
        cycles.samples = samples
        cycles.use_denoising = False
        cycles.max_bounces = 2
        cycles.transparent_max_bounces = 32
        cycles.pixel_filter_type = "BLACKMAN_HARRIS"
        render.film_transparent = True
        render.resolution_x, render.resolution_y = width, height
        render.use_persistent_data = True
        layer = self.scene.view_layers[0]
        layer.use_pass_diffuse_color = True
        layer.use_pass_normal = True
        layer.use_pass_ambient_occlusion = True
        layer.use_pass_material_index = True
        layer.use_pass_emit = emission
        output = render.image_settings
        output.media_type = "MULTI_LAYER_IMAGE"
        output.file_format = "OPEN_EXR_MULTILAYER"
        output.color_depth = "16"
        self.scene.world = bpy.data.worlds.new("w")
        self.scene.world.light_settings.distance = 1.2  # reach of the ambient occlusion (m)
        self.camera = self._add_camera()

    def _add_camera(self):
        camera = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
        camera.data.type = "ORTHO"
        camera.data.clip_end = 500
        self.scene.collection.objects.link(camera)
        self.scene.camera = camera
        return camera

    def shoot(self, name):
        """Computes a picture; `name`: of the temporary file."""
        file = RENDERS / f"{name}.exr"
        self.scene.render.filepath = str(file)
        bpy.ops.render.render(write_still=True)
        channels = _read_layers(file)
        file.unlink()

        def layer(name, parts):
            return np.dstack([channels[f"ViewLayer.{name}.{part}"] for part in parts])

        return Picture(
            colour=layer("Diffuse Color", "RGB"),
            normals=layer("Normal", "XYZ"),
            light=channels["ViewLayer.Ambient Occlusion.R"],
            opacity=channels["ViewLayer.Combined.A"],
            kinds=channels["ViewLayer.Material Index.X"],
            emission=channels.get("ViewLayer.Emission.R"),
        )
