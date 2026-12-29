"""What to publish for each pack, given what the players already have: nothing, the files that changed, or all of it.

A pack is a list of parts: the whole of it, then one more part per update. The game mounts them all, and the file of the
latest part wins. contents.json.gz, in each release of the scenery, holds the fingerprint of every file of every pack as
of that release: it tells what has changed since.
"""

import gzip
import hashlib
import json
import urllib.request

from workshop.packs.writing import PackError, write_part

CONTENTS = "contents.json.gz"
MOST_PARTS = 8
TOO_MUCH = 0.4  # beyond this share of the whole pack, the updates are replaced by a new whole


def lines_of(published):
    """Every pack of the list, those that the route does without included."""
    return [*published.get("packs", []), *published.get("extras", [])]


def latest_release(published):
    """The scenery release with the highest number, among those that the list names; None without any."""
    releases = {part["release"] for pack in lines_of(published) for part in pack["parts"]}
    return max(releases, key=lambda name: int(name.rpartition("-")[2]), default=None)


def published_contents(published, releases):
    """{key: {path in the game: fingerprint}} as of the latest release."""
    release = latest_release(published)
    if release is None:
        return {}
    address = f"{releases}/{release}/{CONTENTS}"
    try:
        with urllib.request.urlopen(address, timeout=60) as answer:
            return json.loads(gzip.decompress(answer.read()))
    except OSError as error:
        raise PackError(f"{address} cannot be read ({error}): without it, what has changed is unknown") from error


def write_contents(contents, target):
    plain = json.dumps(contents, separators=(",", ":")).encode()
    target.write_bytes(gzip.compress(plain, mtime=0))


def changed_files(key, contents, before):
    """The files of a pack that differ from those published, {path in the game: file}.

    A file that has moved to another pack is in both: the game keeps the first one it meets, which would be the old one.
    """
    now = contents[key]
    changed = {name: file for name, file in now.files.items() if before.get(name) != now.fingerprints[name]}
    for name in before.keys() - now.files.keys():
        for other in contents.values():
            if other.fingerprints.get(name, before[name]) != before[name]:
                changed[name] = other.files[name]
    return dict(sorted(changed.items()))


def _worth_an_update(parts, changed):
    updates = sum(part["unpacked"] for part in parts[1:]) + sum(file.stat().st_size for file in changed.values())
    return len(parts) < MOST_PARTS and updates < TOO_MUCH * parts[0]["unpacked"]


def parts_of(key, contents, published, before, release, write_to):
    """The parts of a pack after this release; writes the new one, if there is any.

    published: line of the pack in the list; before: fingerprints of its files; write_to: folder and program of Godot.
    """
    now = contents[key]
    if published and published["version"] == now.version:
        return published["parts"]
    if published and before:
        changed = changed_files(key, contents, before)
        if _worth_an_update(published["parts"], changed):
            identity = hashlib.sha256(published["parts"][-1]["version"].encode() + now.version.encode())
            part = write_part(key, identity.hexdigest()[:12], changed, now.listing, *write_to)
            return [*published["parts"], part | {"release": release}]
    return [write_part(key, now.version, now.files, now.listing, *write_to) | {"release": release}]
