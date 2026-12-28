"""Writes a binary glTF file (.glb). The materials are only names: the game puts its own in their place."""

import json
import struct
from dataclasses import dataclass, field

import numpy as np

COMPONENT_TYPES = {"uint8": 5121, "uint32": 5125, "float32": 5126}
VERTICES, INDICES = 34962, 34963  # targets of the buffers
MAGIC, JSON_CHUNK, BINARY_CHUNK = 0x46546C67, 0x4E4F534A, 0x004E4942


@dataclass
class Primitive:
    """Triangles that share one material."""

    material: str
    positions: np.ndarray  # (n, 3)
    normals: np.ndarray  # (n, 3)
    uv: np.ndarray  # (n, 2)
    triangles: np.ndarray  # (m, 3)
    colours: np.ndarray | None = None  # (n, 4), bytes


@dataclass
class Node:
    name: str
    primitives: list
    transform: np.ndarray = field(default_factory=lambda: np.eye(4))


def placed(position, rotation):
    """Transform of a node, from its place and a (3, 3) rotation."""
    transform = np.eye(4)
    transform[:3, :3] = rotation
    transform[:3, 3] = position
    return transform


class _Buffer:
    """The arrays one after the other, and what glTF wants to know about each."""

    def __init__(self):
        self.data = bytearray()
        self.views = []
        self.accessors = []

    def add(self, array, kind, target=VERTICES, bounds=False, normalized=False):
        """Returns the number of the accessor."""
        array = np.ascontiguousarray(array)
        self.views.append(dict(buffer=0, byteOffset=len(self.data), byteLength=array.nbytes, target=target))
        self.data.extend(array.tobytes())
        self.data.extend(b"\0" * (-len(self.data) % 4))
        accessor = dict(
            bufferView=len(self.views) - 1,
            componentType=COMPONENT_TYPES[array.dtype.name],
            count=len(array),
            type=kind,
        )
        if normalized:
            accessor["normalized"] = True
        if bounds:
            accessor.update(min=array.min(0).tolist(), max=array.max(0).tolist())
        self.accessors.append(accessor)
        return len(self.accessors) - 1

    def add_primitive(self, primitive, material):
        attributes = dict(
            POSITION=self.add(primitive.positions.astype("f4"), "VEC3", bounds=True),
            NORMAL=self.add(primitive.normals.astype("f4"), "VEC3"),
            TEXCOORD_0=self.add(primitive.uv.astype("f4"), "VEC2"),
        )
        if primitive.colours is not None:
            attributes["COLOR_0"] = self.add(primitive.colours, "VEC4", normalized=True)
        indices = self.add(primitive.triangles.astype("u4").ravel(), "SCALAR", INDICES)
        return dict(attributes=attributes, indices=indices, material=material)


def write(path, nodes, generator="Project Valley workshop"):
    buffer = _Buffer()
    materials, meshes, places = [], [], []
    for node in nodes:
        primitives = []
        for primitive in node.primitives:
            if primitive.material not in materials:
                materials.append(primitive.material)
            primitives.append(buffer.add_primitive(primitive, materials.index(primitive.material)))
        places.append(dict(name=node.name, mesh=len(meshes), matrix=node.transform.T.ravel().tolist()))
        meshes.append(dict(name=node.name, primitives=primitives))
    description = dict(
        asset=dict(version="2.0", generator=generator),
        scene=0,
        scenes=[dict(nodes=list(range(len(places))))],
        nodes=places,
        meshes=meshes,
        materials=[dict(name=name) for name in materials],
        accessors=buffer.accessors,
        bufferViews=buffer.views,
        buffers=[dict(byteLength=len(buffer.data))],
    )
    text = json.dumps(description, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(
        struct.pack("<III", MAGIC, 2, 28 + len(text) + len(buffer.data))
        + struct.pack("<II", len(text), JSON_CHUNK)
        + text
        + struct.pack("<II", len(buffer.data), BINARY_CHUNK)
        + buffer.data
    )
