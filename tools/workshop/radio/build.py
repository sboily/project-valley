"""Step "radio": the music of the car radio.

    uv run workshop radio

programme.json says what each station plays: only pieces that their author offers under a free licence, on their own
site or page. They are downloaded once into data/radio/, brought to the same loudness, and written in assets/radio/:

    stations.json      the stations, in the order of the tiles, and what they play
    STATION.png        the tile of a station
    STATION/*.ogg      the pieces

Godot does not import this folder (.gdignore): the game reads the files as they are, like the player's own music.
docs/music.md, the list of the authors, is written at the same time.
"""

import hashlib
import json
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

from workshop.download.client import DownloadError, download_file
from workshop.paths import ASSETS, DATA, ROOT
from workshop.radio.covers import draw_cover
from workshop.radio.credits import in_one_line, write_credits
from workshop.radio.sound import prepare

PROGRAMME = Path(__file__).with_name("programme.json")
ORIGINALS = DATA / "radio" / "originals"
FOLDER = ASSETS / "radio"
NOISE_BEFORE = 4000  # bytes within which the music starts, when a server says something first


def file_name(track):
    """Letters, digits and underscores only."""
    kept = "".join(c if c.isascii() and c.isalnum() else "_" for c in f"{track['artist']} {track['title']}".lower())
    return "_".join(part for part in kept.split("_") if part)


def _without_chatter(content):
    """One of the servers writes a warning of its own, in HTML, before the music."""
    if not content.startswith(b"<"):
        return content
    return content[content.rfind(b"<br />\n", 0, NOISE_BEFORE) + len(b"<br />\n") :]


def fetch(track):
    """The piece as its author offers it, checked against the fingerprint of the programme."""
    file = ORIGINALS / f"{file_name(track)}.mp3"
    if not file.exists():
        download_file(track["source"], file)
        file.write_bytes(_without_chatter(file.read_bytes()))
    if hashlib.sha256(file.read_bytes()).hexdigest() != track["sha256"]:
        raise DownloadError(f"{file} is not the piece that was chosen: {track['source']}")
    return file


def _station(key, station, players):
    folder = FOLDER / key
    folder.mkdir(parents=True, exist_ok=True)
    targets = [folder / f"{file_name(track)}.ogg" for track in station["tracks"]]
    lengths = players.map(prepare, [fetch(track) for track in station["tracks"]], targets)
    tracks = [
        dict(file=f"{key}/{target.name}", title=track["title"], artist=track["artist"], seconds=seconds)
        for track, target, seconds in zip(station["tracks"], targets, lengths, strict=True)
    ]
    for file in set(folder.glob("*.ogg")) - set(targets):
        file.unlink()  # no longer in the programme
    draw_cover(key).save(FOLDER / f"{key}.png")
    return dict(key=key, name=station["name"], style=station["style"], tracks=tracks)


def main():
    programme = json.loads(PROGRAMME.read_text())
    FOLDER.mkdir(parents=True, exist_ok=True)
    (FOLDER / ".gdignore").touch()
    with ProcessPoolExecutor() as players:
        stations = [_station(key, station, players) for key, station in programme["stations"].items()]
    contents = dict(format=1, credits=in_one_line(programme), stations=stations)
    (FOLDER / "stations.json").write_text(json.dumps(contents, ensure_ascii=False, indent=1))
    write_credits(programme, ROOT / "docs" / "music.md")
    for station in stations:
        minutes = sum(track["seconds"] for track in station["tracks"]) / 60
        size = sum((FOLDER / track["file"]).stat().st_size for track in station["tracks"]) / 2**20
        print(f"{station['name']:20} {len(station['tracks']):3} pieces, {minutes:.0f} min, {size:.0f} MB")
