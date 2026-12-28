"""The car of the player without the trademarks of its model, its number plate, and the sheet of the parked cars."""

import io
import json
import struct

from PIL import Image, ImageDraw, ImageFont

from workshop.cars.traffic_drawing import draw_sheets
from workshop.paths import ASSETS, FREE_ASSETS
from workshop.textures.photos import SURFACES

CAR = ASSETS / "car"
MARKED_MATERIALS = "License", "Tireside"  # the number plate and the side of the tyres
EMBLEM = "InteriorSteeringEmblem"  # on the hub of the steering wheel
BASISU = "KHR_texture_basisu"  # glTF extension of the compressed textures
CREDIT = (
    "CC BY 4.0 International, created by Eric Chadwick of Darmstadt Graphics Group GmbH, 2024. Modified: logos removed."
)


def save_parked_cars():
    """Colour + share of paint, and roughness + metal."""
    with Image.open(FREE_ASSETS / "surfaces" / "weathered_brown_planks" / "diff.jpg") as wood:
        colours, finishes = draw_sheets(wood)
    colours.save(SURFACES / "cars_a.png", compress_level=4)
    finishes = finishes.resize((finishes.width // 2, finishes.height // 2), Image.BOX)
    finishes.save(SURFACES / "cars_p.png", compress_level=4)


def save_number_plate():
    picture = Image.new("RGB", (512, 128), (236, 236, 232))
    draw = ImageDraw.Draw(picture)
    for left, right in ((0, 52), (460, 512)):
        draw.rectangle((left, 0, right, 128), fill=(20, 60, 160))

    def write(centre, text, size, colour="white"):
        draw.text(centre, text, fill=colour, font=ImageFont.load_default(size=size), anchor="mm")

    write((26, 96), "F", 34)
    write((486, 96), "38", 30)
    write((256, 64), "GR-091-LM", 82, (18, 18, 18))
    picture.save(CAR / "number_plate.png")


# ---------------------------------------------------------------- trademarks
def _read_glb(file):
    """The description of the scene, and the block of data that it refers to."""
    content = file.read_bytes()
    length = struct.unpack("<I", content[12:16])[0]
    return json.loads(content[20 : 20 + length]), content[28 + length :]


def _write_glb(file, scene, data):
    text = json.dumps(scene, separators=(",", ":"), ensure_ascii=False).encode()
    text += b" " * (-len(text) % 4)
    header = struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data))
    text_header, data_header = struct.pack("<I4s", len(text), b"JSON"), struct.pack("<I4s", len(data), b"BIN\0")
    file.write_bytes(header + text_header + text + data_header + data)


def _logo_images(scene):
    """Images of the marked materials, without the shading that all the parts share."""
    logos = set()
    for material in scene["materials"]:
        if material.get("name") in MARKED_MATERIALS:
            colour = material["pbrMetallicRoughness"].get("baseColorTexture")
            for use in (colour, material.get("normalTexture")):
                if use:
                    logos.add(scene["textures"][use["index"]]["extensions"][BASISU]["source"])
    return logos


def _views_of(scene, meshes):
    """The pieces of data that some meshes use."""
    views = set()
    for mesh in meshes:
        for primitive in mesh["primitives"]:
            for accessor in (*primitive["attributes"].values(), primitive["indices"]):
                views.add(scene["accessors"][accessor]["bufferView"])
    return views


def _remove_emblem(scene):
    """Returns the pieces of data that nothing uses any more."""
    emblems = {node["mesh"] for node in scene["nodes"] if node.get("name") == EMBLEM and "mesh" in node}
    for node in scene["nodes"]:
        if node.get("mesh") in emblems:
            del node["mesh"]
    removed = [mesh for k, mesh in enumerate(scene["meshes"]) if k in emblems]
    kept = [mesh for k, mesh in enumerate(scene["meshes"]) if k not in emblems]
    return _views_of(scene, removed) - _views_of(scene, kept)


def _black_picture():
    """Black, because other parts use the same images for a light that is off."""
    file = io.BytesIO()
    Image.new("RGB", (4, 4)).save(file, "PNG")
    return file.getvalue()


def _rebuilt_data(scene, data, erased, blackened):
    """The pieces of data one after the other, some filled with zeros, others replaced by a black picture."""
    black, rebuilt = _black_picture(), bytearray()
    for k, view in enumerate(scene["bufferViews"]):
        start = view.get("byteOffset", 0)
        piece = data[start : start + view["byteLength"]]
        if k in erased:
            piece = bytes(len(piece))
        if k in blackened:
            piece = black
        view["byteOffset"], view["byteLength"] = len(rebuilt), len(piece)
        rebuilt += piece + bytes(-len(piece) % 4)
    scene["buffers"][0]["byteLength"] = len(rebuilt)
    return rebuilt


def save_car_without_logos():
    """The Car Concept model carries Khronos and 3D Commerce on the number plate, on the side of the tyres and on the
    hub of the steering wheel. The game redraws the plate and the tyres anyway (car_body.gd)."""
    scene, data = _read_glb(FREE_ASSETS / "car" / "CarConcept.glb")
    logos = _logo_images(scene)
    erased = _remove_emblem(scene)
    data = _rebuilt_data(scene, data, erased, {scene["images"][logo]["bufferView"] for logo in logos})
    for logo in logos:
        scene["images"][logo]["mimeType"] = "image/png"
    for texture in scene["textures"]:
        image = texture.get("extensions", {}).get(BASISU, {}).get("source")
        if image in logos:
            texture["source"] = image
            del texture["extensions"]
    scene["asset"]["copyright"] = CREDIT
    _write_glb(CAR / "CarConcept.glb", scene, data)


def save_cars():
    CAR.mkdir(exist_ok=True)
    save_parked_cars()
    save_car_without_logos()
    save_number_plate()
