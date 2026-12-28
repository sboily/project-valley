"""Reads and writes one pack: finds what Godot made of each file, has Godot write a .pck, then compresses it.

A .pvp file is an ordinary .pck compressed in blocks: "PVP1", then for each block its raw size, its compressed size (32
bits each, little endian) and a zstd frame. The game reads it in godot/src/packs/pack_download.gd.
"""

import hashlib
import json
import os
import re
import struct
import subprocess
from dataclasses import dataclass
from pathlib import Path

import zstandard

from workshop.paths import GAME

BLOCK = 8 << 20  # bytes
COMPRESSION = 15  # level of zstd


class PackError(Exception):
    """The pack cannot be written: the message says why."""


# ---------------------------------------------------------------- what Godot made of the files
def _note(path):
    return GAME / f"{path}.import"


def _game_files(path, work):
    """Pairs (path in the game, file) that the game needs to load res://path: this file, or what Godot made of it."""
    if not _note(path).exists():
        return [(f"res://{path}", GAME / path)]
    remap = _note(path).read_text().split("[deps]")[0]  # the rest only serves the editor
    made = re.findall(r'^path[^=\n]*="res://([^"]+)"', remap, re.MULTILINE)
    if not made:
        return []  # "keep" or skipped
    lost = [file for file in made if not (GAME / file).exists()]
    if lost:
        raise PackError(f"{path} has not been imported ({lost[0]} is missing): run Godot with --import first")
    short = work / "import" / f"{path}.import"
    short.parent.mkdir(parents=True, exist_ok=True)
    short.write_text(remap)
    return [(f"res://{path}.import", short), *((f"res://{file}", GAME / file) for file in made)]


def _identifiers(paths):
    """The identifiers by which the models designate their images: Godot only knows those of its own project."""
    found = {}
    for path in paths:
        if _note(path).exists():
            identifier = re.search(r'^uid="(uid://\w+)"', _note(path).read_text(), re.MULTILINE)
            if identifier:
                found[identifier[1]] = f"res://{path}"
    return found


@dataclass(frozen=True)
class Content:
    """Everything a pack holds, as Godot has imported it."""

    files: dict  # path in the game -> file
    fingerprints: dict  # path in the game -> SHA-256
    listing: bytes  # what packs.gd reads when it mounts the pack
    version: str  # fingerprint of all this: a pack that has not changed keeps its version


def read_content(pack, work):
    files = dict(sorted(file for path in pack.paths for file in _game_files(path, work)))
    fingerprints = {name: hashlib.sha256(file.read_bytes()) for name, file in files.items()}
    listing = {"identifiers": _identifiers(pack.paths)} if pack.tiles is None else {"tiles": pack.tiles}
    listing = json.dumps(listing).encode()
    whole = hashlib.sha256(listing)
    for name, fingerprint in fingerprints.items():
        whole.update(name.encode() + fingerprint.digest())
    fingerprints = {name: fingerprint.hexdigest() for name, fingerprint in fingerprints.items()}
    return Content(files, fingerprints, listing, whole.hexdigest()[:12])


# ---------------------------------------------------------------- writing
def _write_pck(files, work, engine):
    file_list, target = work / "list.json", work / "raw.pck"
    file_list.write_text(json.dumps([[name, str(file)] for name, file in files]))
    script = Path(__file__).with_name("write_pack.gd")
    command = [engine, "--headless", "--path", GAME, "--script", script, "--", file_list, target]
    done = subprocess.run(command, capture_output=True, text=True, env=os.environ | {"GAME_TEST": "1"}, check=False)
    if done.returncode or not target.exists():
        raise PackError(f"{work.name}: Godot could not write the pack\n{done.stderr[-2000:]}")
    return target


def _compress(source, target):
    """Returns the size and the fingerprint of the compressed file."""
    compressor = zstandard.ZstdCompressor(level=COMPRESSION)
    fingerprint = hashlib.sha256()
    with source.open("rb") as raw, target.open("wb") as compressed:

        def write(data):
            compressed.write(data)
            fingerprint.update(data)

        write(b"PVP1")
        while block := raw.read(BLOCK):
            small = compressor.compress(block)
            write(struct.pack("<II", len(block), len(small)) + small)
    return target.stat().st_size, fingerprint.hexdigest()


def write_part(key, version, files, listing, out, engine):
    """Writes OUT/KEY-VERSION.pvp; returns its description in the manifest. `engine`: the program of Godot."""
    work = out / "work" / key
    work.mkdir(parents=True, exist_ok=True)
    listing_file = work / "listing.json"
    listing_file.write_bytes(listing)
    listed = [*files.items(), (f"res://packs/{key}-{version}.json", listing_file)]
    raw, target = _write_pck(listed, work, engine), out / f"{key}-{version}.pvp"
    size, fingerprint = _compress(raw, target)
    unpacked = raw.stat().st_size
    raw.unlink()
    sizes = f"{unpacked / 1e6:7.0f} MB -> {size / 1e6:6.0f} MB"
    print(f"{key:12} {len(listed):6} files {sizes}  {target.name}", flush=True)
    return {"version": version, "file": target.name, "size": size, "unpacked": unpacked, "sha256": fingerprint}
