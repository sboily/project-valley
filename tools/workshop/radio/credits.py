"""Who made the music of the radio, where it is from, under which licence: docs/music.md, and one line in the game."""

from itertools import groupby
from urllib.parse import quote, urlparse

HEADER = """# Music of the car radio

Written by `uv run workshop radio` from `tools/workshop/radio/programme.json`: do not edit by hand.

These pieces are not under the licence of this project: each remains the work of its author, who offers it under the
free licence given below. What was changed: silence cut at both ends, loudness, file format. The stations and their
names are invented.
"""


def in_one_line(programme):
    """The authors with their sites, by licence."""
    played = {track["artist"] for station in programme["stations"].values() for track in station["tracks"]}
    authors = [(name, author) for name, author in programme["authors"].items() if name in played]
    groups = []
    for licence, members in groupby(authors, lambda pair: pair[1]["licence"]):
        names = ", ".join(f"{name} ({urlparse(author['site']).netloc})" for name, author in members)
        groups.append(f"{names}: {licence}")
    return "; ".join(groups)


def write_credits(programme, file):
    lines = [HEADER]
    for station in programme["stations"].values():
        lines += [
            f"\n## {station['name']} ({station['style'].lower()})\n",
            "| Piece | Author | Licence |",
            "|---|---|---|",
        ]
        for track in station["tracks"]:
            author = programme["authors"][track["artist"]]
            piece = f"[{track['title']}]({quote(track['source'], safe=':/?=&%')})"
            lines.append(
                f"| {piece} | [{track['artist']}]({author['site']}) | [{author['licence']}]({author['terms']}) |"
            )
    file.write_text("\n".join(lines) + "\n")
