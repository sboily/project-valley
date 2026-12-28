"""Files written by the downloads: complete or absent, and never outside their folder."""

from contextlib import contextmanager


@contextmanager
def whole_file(target):
    """Opens a file that only takes its name once it is complete: whatever is in data/ can be trusted, even after an
    interruption."""
    target.parent.mkdir(parents=True, exist_ok=True)
    part = target.with_name(target.name + ".part")
    with part.open("wb") as out:
        yield out
    part.replace(target)


def inside(folder, name):
    """Path of a file whose name comes from a server."""
    path = folder / name
    if not path.resolve().is_relative_to(folder.resolve()):
        raise ValueError(f"{name!r} would be written outside {folder}")
    return path
