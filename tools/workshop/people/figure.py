"""One figure for the game: its meshes, bound to a few bones, and what each motion does to these bones."""

from dataclasses import dataclass

import numpy as np

from workshop.people.cast import EXTRACTED
from workshop.people.skeleton import BONES, FEET, HANDS, Skeleton

LEVELS = 3
BODY, HEAD, HAIR = range(3)
# where the three pictures of a figure go on its sheet: top left corner and size, in shares of the sheet
PLACES = {BODY: (0, 0, 2 / 3, 1), HEAD: (2 / 3, 0, 1 / 3, 1 / 2), HAIR: (2 / 3, 1 / 2, 1 / 3, 1 / 2)}
SOLE = 0.004  # the feet sink this much into the ground (m)


@dataclass
class Mesh:
    vertices: np.ndarray
    normals: np.ndarray
    uv: np.ndarray
    bones: np.ndarray  # (n, 4), ranks in BONES
    weights: np.ndarray  # (n, 4), out of 255
    triangles: np.ndarray


class Figure:
    def __init__(self, key, without=""):
        """without: word in the name of a material; what is made of it is left out."""
        with np.load(EXTRACTED / f"{key}.npz") as arrays:
            self.arrays = {name: arrays[name] for name in arrays.files}
        self.skeleton = Skeleton.of(self.arrays)
        self.rest = np.array([self.skeleton.names.index(name) for name in BONES])
        names = [str(name) for name in self.arrays["materials"]]
        if without:
            self._leave_out([rank for rank, name in enumerate(names) if without in name])
            names = [name for name in names if without not in name]
        self.materials = [_kind(name) for name in names]

    def _leave_out(self, materials):
        """The ranks of the other materials must come first."""
        for level in range(LEVELS):
            kept = ~np.isin(self.arrays[f"material{level}"], materials)
            used, ranks = np.unique(self.arrays[f"triangles{level}"][kept], return_inverse=True)
            self.arrays[f"material{level}"] = self.arrays[f"material{level}"][kept]
            self.arrays[f"triangles{level}"] = ranks.reshape(-1, 3)
            for name in ("vertices", "normals", "uv", "weights"):
                self.arrays[f"{name}{level}"] = self.arrays[f"{name}{level}"][used]

    def meshes(self, relaxed):
        """relaxed: motion that shows how the fingers bend."""
        self._bend_fingers(relaxed)
        return [self._mesh(level) for level in range(LEVELS)]

    def _bend_fingers(self, motion):
        """The fingers are straight at rest, and the game does not know them: they are bent once and for all."""
        skeleton = self.skeleton
        turns = motion.turns[:1]
        places = skeleton.pose(turns, motion.hips[:1])
        for bone in range(len(skeleton.names)):
            hand = BONES[skeleton.carrier(bone)]
            if hand not in HANDS or skeleton.names[bone] == hand:
                continue
            wrist = skeleton.names.index(hand)
            to_rest = skeleton.turns[wrist] @ turns[0, wrist].T
            turn = to_rest @ turns[0, bone] @ skeleton.turns[bone].T
            place = skeleton.places[wrist] + to_rest @ (places[0, bone] - places[0, wrist])
            for level in range(LEVELS):
                share = self.arrays[f"weights{level}"][:, bone, None]
                for key, moved in (
                    (f"vertices{level}", lambda v, t=turn, p=place, b=bone: p + (v - skeleton.places[b]) @ t.T),
                    (f"normals{level}", lambda n, t=turn: n @ t.T),
                ):
                    first = self.arrays.setdefault(f"straight {key}", self.arrays[key].copy())
                    self.arrays[key] = self.arrays[key] + share * (moved(first) - first)

    def _mesh(self, level):
        take = {name: self.arrays[f"{name}{level}"] for name in ("vertices", "normals", "uv", "weights", "triangles")}
        weights = np.zeros((len(take["vertices"]), len(BONES)))
        for bone in range(len(self.skeleton.names)):
            weights[:, self.skeleton.carrier(bone)] += take["weights"][:, bone]
        strongest = np.argsort(-weights, axis=1)[:, :4]
        kept = np.take_along_axis(weights, strongest, 1)
        kept = np.round(kept / kept.sum(1, keepdims=True) * 255)
        kept[:, 0] += 255 - kept.sum(1)
        return Mesh(
            take["vertices"].astype("<f4"),
            take["normals"].astype("<f4"),
            self._on_sheet(take["uv"], take["triangles"], self.arrays[f"material{level}"]).astype("<f4"),
            strongest.astype("u1"),
            kept.astype("u1"),
            take["triangles"][:, ::-1].astype("<u4"),  # Godot turns the other way round
        )

    def _on_sheet(self, uv, triangles, material):
        found = np.zeros_like(uv)
        for rank, kind in enumerate(self.materials):
            x, y, width, height = PLACES[kind]
            vertices = np.unique(triangles[material == rank])
            inside = np.clip(uv[vertices], 0, 1)
            found[vertices] = np.c_[x + inside[:, 0] * width, y + (1 - inside[:, 1]) * height]
        return found

    def carried(self, motion):
        """What a motion does to each bone: (pictures, bones, 3, 4), to be applied to the vertices at rest."""
        skeleton = self.skeleton
        size = skeleton.places[skeleton.names.index("Pelvis"), 1] / motion.hips[:, 1].max()
        places = skeleton.pose(motion.turns, motion.hips * size)
        turns = motion.turns[:, self.rest] @ np.swapaxes(skeleton.turns[self.rest], 1, 2)
        shift = places[:, self.rest] - np.einsum("nbij,bj->nbi", turns, skeleton.places[self.rest])
        shift[..., 1] -= self._lowest(turns, shift) + SOLE
        return np.concatenate([turns, shift[..., None]], 3)

    def grips(self, carried):
        """Where the left hand closes on something, picture by picture."""
        hand, finger = (self.skeleton.names.index(name) for name in ("L Hand", "L Finger2"))
        palm = (self.skeleton.places[hand] + self.skeleton.places[finger]) / 2
        return np.einsum("nij,j->ni", carried[:, BONES.index("L Hand")], [*palm, 1])

    def _lowest(self, turns, shift):
        """Altitude of the soles, at the moment when they are lowest."""
        lowest = np.inf
        weights = self.arrays["weights0"]
        for name in FEET:
            sole = self.arrays["vertices0"][weights[:, self.skeleton.names.index(name)] > 0.6]
            if len(sole):
                bone = BONES.index(name)
                heights = np.einsum("nj,vj->nv", turns[:, bone, 1], sole) + shift[:, bone, 1:2]
                lowest = min(lowest, np.median(heights.min(1)) if len(turns) > 60 else heights.min())
        return lowest


def _kind(material):
    for kind, word in ((HAIR, "opacity"), (HEAD, "head"), (BODY, "body")):
        if word in material:
            return kind
    raise ValueError(f"unknown material: {material}")
