"""What to publish for each pack, given what the players already have: nothing, the files that changed, or all of it.

A pack is a list of parts: the whole of it, then one more part per update. The game mounts them all, and the file of the
latest part wins. contents.json.gz, in each release of the scenery, holds the fingerprint of every file that the parts
of every pack hold as of that release: it tells what has changed since.

A file that has moved to another pack stays in the older parts of the one it has left. The game keeps the first one it
meets, which can be that one: each time the file changes, both packs receive it.
"""

import gzip
import hashlib
import json
import urllib.request

from workshop.packs.writing import PackError, write_part

CONTENTS = "contents.json.gz"
MOST_PARTS = 16  # one download each
TOO_MUCH = 0.5  # beyond this share of the download of the whole pack, the updates are replaced by a new whole


def lines_of(published):
    """Every pack of the list, those that the route does without included."""
    return [pack for kind in ("packs", "extras", "branches") for pack in published.get(kind, [])]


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
    """The files of a pack that differ from those published, those that it has left behind included."""
    now = contents[key]
    changed = {name: file for name, file in now.files.items() if before.get(name) != now.fingerprints[name]}
    for name, other in _left_behind(key, contents, before):
        if other.fingerprints[name] != before[name]:
            changed[name] = other.files[name]
    return dict(sorted(changed.items()))


def _left_behind(key, contents, before):
    """Pairs (path in the game, content of the pack where it now is) of the files that have moved to another pack."""
    gone = before.keys() - contents[key].files.keys()
    return [(name, other) for other in contents.values() for name in gone & other.files.keys()]


def held_by(key, contents, before, parts):
    """{path in the game: fingerprint} of all that the parts of a pack hold, once these are published."""
    now = contents[key].fingerprints
    if len(parts) == 1:
        return now
    return before | {name: other.fingerprints[name] for name, other in _left_behind(key, contents, before)} | now


def _worth_an_update(parts, changed):
    """A new whole spares the new players the replaced files, but everyone else downloads the whole pack again."""
    whole = parts[0]
    new = sum(file.stat().st_size for file in changed.values()) * whole["size"] / whole["unpacked"]
    updates = sum(part["size"] for part in parts[1:]) + new
    return len(parts) < MOST_PARTS and updates < TOO_MUCH * whole["size"]


def parts_of(key, contents, published, before, release, write_to):
    """The parts of a pack after this release; writes the new one, if there is any.

    published: line of the pack in the list; before: fingerprints of its files; write_to: folder and program of Godot.
    """
    now = contents[key]
    if published and before:
        changed = changed_files(key, contents, before)
        if not changed:
            return published["parts"]
        if _worth_an_update(published["parts"], changed):
            identity = hashlib.sha256(published["parts"][-1]["version"].encode() + now.version.encode())
            part = write_part(key, identity.hexdigest()[:12], changed, now.listing, *write_to)
            return [*published["parts"], part | {"release": release}]
    return [write_part(key, now.version, now.files, now.listing, *write_to) | {"release": release}]


def version_of(parts, published):
    """Version of a pack in the list. The game offers to start again when it is not the one in use: it changes with the
    parts, even if they only bring files that the pack has left behind.
    """
    return published["version"] if published and parts == published["parts"] else parts[-1]["version"]
