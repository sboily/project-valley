"""Materials of the scenery in Blender, by name: photo, tint carried by the vertices, or plain colour."""

import bpy

from workshop.paths import TEXTURES_OF_ROUTE, photo_of

PLAIN = (0.6, 0.6, 0.6, 1)
COLOURS = dict(
    pool_water=(0.05, 0.09, 0.09, 1),
    v_glass=(0.03, 0.036, 0.042, 1),
    paint=(0.8, 0.8, 0.76, 1),
    water=(0.05, 0.11, 0.1, 1),
    lights=(0.2, 0.2, 0.2, 1),
    light_pole=(0.12, 0.13, 0.14, 1),
    delineator=(0.85, 0.85, 0.83, 1),
    red=(0.6, 0.03, 0.05, 1),
    dark=(0.03, 0.03, 0.03, 1),
    steel=(0.62, 0.64, 0.66, 1),
    vault=(0.5, 0.48, 0.44, 1),
    pavement=(0.55, 0.55, 0.54, 1),
    lamp_warm=(1, 0.72, 0.4, 1),
    lamp_neutral=(1, 0.9, 0.75, 1),
    lamp_white=(0.95, 0.97, 1, 1),
    orange=(0.75, 0.25, 0.03, 1),
    fan=(0.5, 0.52, 0.54, 1),
)
ROUGHNESS = dict(steel=0.45, concrete=0.9, vault=0.85, pavement=0.95)
# linings of the tunnels that only the game tells apart
LIKE = dict(
    tun_formed="tun_vault",
    tun_pavement="pavement",
    tun_kerb="kerb",
    tun_lining="tun_sprayed",
    tun_worn="tun_sprayed",
)


def is_tinted(name):
    """Whether the vertices carry a colour that multiplies the photo."""
    return name.startswith(("facade", "roof", "kerb", "v_"))


def principled(material):
    """The node that holds the look of a material."""
    if not material.node_tree:
        material.use_nodes = True
    return next(node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED")


def _photo_node(nodes, image):
    photo = nodes.new("ShaderNodeTexImage")
    photo.image = bpy.data.images.load(str(image), check_existing=True)
    photo.location = (-600, 300)
    return photo.outputs["Color"]


def _tint_node(tree, colour):
    """The colour of the vertices, multiplied by the photo if there is one."""
    tint = tree.nodes.new("ShaderNodeVertexColor")
    tint.layer_name = "Color"
    tint.location = (-600, 0)
    if not colour:
        return tint.outputs["Color"]
    product = tree.nodes.new("ShaderNodeMix")
    product.data_type = "RGBA"
    product.blend_type = "MULTIPLY"
    product.inputs[0].default_value = 1
    product.location = (-300, 200)
    tree.links.new(colour, product.inputs[6])
    tree.links.new(tint.outputs["Color"], product.inputs[7])
    return product.outputs[2]


class Materials:
    """Makes each material once. To be thrown away with the content of the scene.

    `bare`: for the tiles of the game, where a material is little more than a name: Godot puts its own.
    """

    def __init__(self, bare=False):
        self.bare = bare
        self.made = {}

    def get(self, name, **look):
        """`look`: see _make()."""
        if name not in self.made:
            if self.bare:
                look = {key: value for key, value in look.items() if key in ("roughness", "metal")}
            self.made[name] = self._make(name, **look)
        return self.made[name]

    @staticmethod
    def _make(name, image=None, colour=None, emission=0.0, metal=0.0, roughness=0.92, tinted=False):
        material = bpy.data.materials.new(name)
        material.use_backface_culling = True
        look = principled(material)
        look.inputs["Roughness"].default_value = roughness
        look.inputs["Metallic"].default_value = metal
        look.inputs["Specular IOR Level"].default_value = 0.25
        source = _photo_node(material.node_tree.nodes, image) if image else None
        if tinted:
            source = _tint_node(material.node_tree, source)
        if source:
            material.node_tree.links.new(source, look.inputs["Base Color"])
        elif colour:
            look.inputs["Base Color"].default_value = colour
        if emission:
            look.inputs["Emission Color"].default_value = colour
            look.inputs["Emission Strength"].default_value = emission
        return material

    def of_mesh(self, name, tile):
        """The material that the "geometry" step calls by this name, in this tile."""
        if not self.bare:
            name = LIKE.get(name, name)
        if name in ("ground", "roof_flat"):  # the aerial photo
            return self.get(f"{name}_{tile}", image=photo_of(tile.split("_")), roughness=1.0)
        folder = TEXTURES_OF_ROUTE / "materials"
        if name in ("roadway", "parking"):
            return self.get(name, image=folder / "asphalt_c.jpg", roughness=0.9)
        if name == "water":
            return self.get(name, colour=COLOURS[name], roughness=0.08)
        files = (folder / f"{name}{end}" for end in ("_c.jpg", ".jpg", "_c.png", ".png"))
        if photo := next((file for file in files if file.exists()), None):
            tinted = is_tinted(name)
            return self.get(name, image=photo, roughness=0.95 if tinted else 0.88, tinted=tinted)
        return self.get(
            name,
            colour=COLOURS.get(name, PLAIN),
            emission=6.0 if name.startswith("lamp_") else 0.0,
            metal=0.7 if name == "steel" else 0.0,
            roughness=ROUGHNESS.get(name, 0.9),
        )
