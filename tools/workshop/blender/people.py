"""Step "people", first half: takes the figures and the motions of Microsoft Rocketbox out of their FBX files.

    Blender -b --factory-startup --disable-autoexec -P tools/workshop/blender/people.py -- [K N]

K N: only the share number K, from 0, of the work split between N processes. Writes data/people/<figure>.npz (one
simplified mesh per level of detail, with its weights, and the bones at rest) and data/people/<motion>.npz (the bones,
picture by picture). Metres; front towards +Z, left towards +X, y up. The second half is workshop/people/build.py.
"""

import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))  # Blender runs this file by itself

from workshop.people.cast import (
    CHILD,
    CHILD_MOVES,
    EXTRACTED,
    FIGURES,
    MOVES,
    RESCUER,
    RESCUER_MOVES,
    SOURCE,
    UMBRELLA,
)

LEVELS = (0.62, 0.25, 0.07)  # share of the triangles that each level of detail keeps
TO_GAME = np.array([[1.0, 0, 0], [0, 0, 1], [0, -1, 0]])  # Blender has z up, and the figures face -y


def main():
    share, processes = map(int, sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else (0, 1))
    EXTRACTED.mkdir(exist_ok=True)
    work = [(read_figure, figure) for figure in [*FIGURES, RESCUER, CHILD]]
    work += [(read_move, sex, move) for move in [*MOVES, UMBRELLA] for sex in "fm"]
    work += [(read_move, "m", move) for move in RESCUER_MOVES if move not in MOVES]
    work += [(read_move, "f", move) for move in CHILD_MOVES if move not in MOVES]
    for read, *what in work[share::processes]:
        read(*what)


def _open(file):
    """The skeleton and the mesh of a file, in an empty scene."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(file))
    kinds = {thing.type: thing for thing in bpy.data.objects}
    return kinds["ARMATURE"], kinds.get("MESH")


def _short(bone):
    """Its name without that of the skeleton: "Bip01" for an adult, "Bip02" for a child."""
    return bone.removeprefix("Bip01 ").removeprefix("Bip02 ")


def _bones(armature):
    """Name -> rotation (3, 3) and place of each bone, as posed now."""
    world = np.array(armature.matrix_world)
    found = {}
    for bone in armature.pose.bones:
        matrix = world @ np.array(bone.matrix)
        turn = matrix[:3, :3] / np.linalg.norm(matrix[:3, :3], axis=0)
        found[_short(bone.name)] = TO_GAME @ turn, TO_GAME @ matrix[:3, 3]
    return found


def _parents(armature):
    return {_short(b.name): (_short(b.parent.name) if b.parent else "") for b in armature.data.bones}


def read_figure(figure):
    armature, body = _open(SOURCE / "Avatars" / figure.name / "Export" / f"{figure.key}.fbx")
    armature.data.pose_position = "REST"
    bpy.context.view_layer.update()
    rest = _bones(armature)
    arrays = dict(
        bones=np.array(list(rest)),
        parents=np.array([_parents(armature)[name] for name in rest]),
        turns=np.array([turn for turn, _ in rest.values()]),
        places=np.array([place for _, place in rest.values()]),
        materials=np.array([material.name for material in body.data.materials]),
    )
    ranks = [list(rest).index(_short(group.name)) for group in body.vertex_groups]
    for modifier in list(body.modifiers):
        body.modifiers.remove(modifier)
    for level, share in enumerate(LEVELS):
        simplify = body.modifiers.new("simplify", "DECIMATE")
        simplify.ratio = share
        simplify.use_collapse_triangulate = True
        shape = body.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        for key, values in _arrays_of(shape, np.array(body.matrix_world), ranks, len(rest)).items():
            arrays[f"{key}{level}"] = values
        body.modifiers.remove(simplify)
    np.savez_compressed(EXTRACTED / f"{figure.key}.npz", **arrays)
    print(figure.key, [len(arrays[f"triangles{k}"]) for k in range(len(LEVELS))], arrays["materials"], flush=True)


def _arrays_of(shape, world, ranks, bones):
    """Vertices, their weights, and triangles with their material; a vertex is repeated where the picture has a seam."""
    shape.calc_loop_triangles()
    count = len(shape.vertices)
    places, normals = np.empty(count * 3, "f4"), np.empty(count * 3, "f4")
    shape.vertices.foreach_get("co", places)
    shape.vertices.foreach_get("normal", normals)
    corners = np.empty(len(shape.loop_triangles) * 3, "i4")
    shape.loop_triangles.foreach_get("loops", corners)
    materials = np.empty(len(shape.loop_triangles), "i4")
    shape.loop_triangles.foreach_get("material_index", materials)
    owner = np.empty(len(shape.loops), "i4")
    shape.loops.foreach_get("vertex_index", owner)
    uv = np.empty(len(shape.loops) * 2, "f4")
    shape.uv_layers[0].uv.foreach_get("vector", uv)
    weights = np.zeros((count, bones), "f4")
    for vertex in shape.vertices:
        for group in vertex.groups:
            weights[vertex.index, ranks[group.group]] += group.weight
    turn = world[:3, :3] / np.linalg.norm(world[:3, :3], axis=0)
    seams = np.c_[owner[corners], np.round(uv.reshape(-1, 2)[corners] * 4096)]
    _, first, triangles = np.unique(seams, axis=0, return_index=True, return_inverse=True)
    kept = owner[corners][first]
    return dict(
        vertices=((places.reshape(-1, 3) @ world[:3, :3].T + world[:3, 3]) @ TO_GAME.T)[kept],
        normals=(normals.reshape(-1, 3) @ turn.T @ TO_GAME.T)[kept],
        uv=uv.reshape(-1, 2)[corners][first],
        weights=weights[kept],
        triangles=triangles.reshape(-1, 3),
        material=materials,
    )


def read_move(sex, move):
    file = next((SOURCE / "Animations").glob(f"*/{sex}_{move.name}.max.fbx"))
    armature, _ = _open(file)
    action = armature.animation_data.action
    first, last = (int(frame) for frame in action.frame_range)
    frames = []
    for frame in range(first, last + 1, move.every):
        bpy.context.scene.frame_set(frame)
        frames.append(_bones(armature))
    names = list(frames[0])
    np.savez_compressed(
        EXTRACTED / f"{sex}_{move.name}.npz",
        bones=np.array(names),
        turns=np.array([[frame[name][0] for name in names] for frame in frames]),
        places=np.array([[frame[name][1] for name in names] for frame in frames]),
        seconds=(last - first) / bpy.context.scene.render.fps,
    )
    print(sex, move.name, len(frames), "pictures", flush=True)


if __name__ == "__main__":
    main()
