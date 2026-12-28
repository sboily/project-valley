"""Reads the meshes of Ogre-Next (version 2.1), the format of the free models of Stunt Rally 3.

A file is a series of chunks: identifier (2 bytes), length with this heading (4 bytes), content.
"""

import struct

import numpy as np

from workshop.cars.glb import Primitive

SUBMESH, INDICES, VERTICES, DECLARATION, VERTEX_DATA = 0x4000, 0x4300, 0x4330, 0x4331, 0x4332
HEADING = 6  # bytes
# type of a vertex element -> size in bytes, kind and number of its values
ELEMENT_TYPES = {
    0x24: (8, "<f2", 4),
    0x20: (8, "<i2", 4),
    0x0A: (4, "u1", 4),
    0x0B: (4, "u1", 4),
    0x23: (4, "<f2", 2),
    0x02: (12, "<f4", 3),
    0x01: (8, "<f4", 2),
    0x03: (16, "<f4", 4),
}
POSITION, NORMAL, TEXTURE_COORDINATES = 1, 4, 7  # what an element holds
QUATERNION = 0x20  # a normal and its tangent, in one rotation


def read_meshes(path):
    """One primitive per submesh, with the name that its material has in Ogre."""
    data = path.read_bytes()
    at = data.index(b"\n", data.index(b"\n") + 7) + 2  # after the two lines of text of the start
    meshes = []
    while at + HEADING <= len(data):
        kind, length = _heading(data, at)
        if kind != SUBMESH:
            break
        meshes.append(_read_submesh(data, at))
        at += length
    return meshes


def _heading(data, at):
    return struct.unpack_from("<HI", data, at)


def _expect(data, at, kind):
    """Length of the chunk, which must be of this kind."""
    found, length = _heading(data, at)
    if found != kind:
        raise ValueError(f"chunk {found:#x} instead of {kind:#x} at byte {at}")
    return length


def _read_submesh(data, at):
    end = data.index(b"\n", at + HEADING)
    material = data[at + HEADING : end].decode("ascii", "replace")
    at = end + 3
    _expect(data, at, INDICES)
    count, wide = struct.unpack_from("<IB", data, at + HEADING)
    at += 11
    triangles = np.frombuffer(data, "<u4" if wide else "<u2", count, at).astype(int).reshape(-1, 3)
    at += count * (4 if wide else 2)
    _expect(data, at, VERTICES)
    count = struct.unpack_from("<I", data, at + HEADING)[0]
    at += 11
    length = _expect(data, at, DECLARATION)
    declaration = data[at + HEADING : at + length]
    at += length
    _expect(data, at, VERTEX_DATA)
    size = data[at + 7]  # of a vertex, in bytes
    vertices = np.frombuffer(data, "u1", count * size, at + 8).reshape(count, size)
    return Primitive(material, *_read_vertices(vertices, declaration), triangles)


def _read_vertices(vertices, declaration):
    """Positions, normals and texture coordinates."""
    positions = normals = uv = None
    offset = 0
    for kind, holds in zip(declaration[1::2], declaration[2::2], strict=False):
        size, value, dimension = ELEMENT_TYPES[kind]
        values = np.frombuffer(vertices[:, offset : offset + size].tobytes(), value)
        values = values.reshape(len(vertices), dimension).astype(float)
        offset += size
        if holds == POSITION:
            positions = values[:, :3]
        elif holds == NORMAL:
            normals = _normals_of_quaternions(values / 32767) if kind == QUATERNION else values[:, :3]
        elif holds == TEXTURE_COORDINATES and (uv is None or np.ptp(uv, axis=0).max() < 0.05):
            uv = values[:, :2]  # some models have a first set that is empty
    if offset != vertices.shape[1]:
        raise ValueError(f"vertices of {vertices.shape[1]} bytes, {offset} of them described")
    return positions, normals / np.maximum(np.linalg.norm(normals, axis=1), 1e-9)[:, None], uv


def _normals_of_quaternions(quaternions):
    x, y, z, w = quaternions.T
    return np.c_[1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y)]
