"""The "ski-lifts" step: the lifts of the valley of Serre Chevalier, for the game (src/world/ski_lifts/).

Reads data/ski_lifts.json, the survey of the mountains and the meshes of the "geometry" step. Writes ski_lifts.json: x
to the east, y up, z to the south, from an origin of each lift; directions are turns around y, from +z towards +x.
Also cuts the trees in the way.
"""

import json

import numpy as np

from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH
from workshop.paths import ASSETS
from workshop.ski_lifts import ground
from workshop.ski_lifts.clearing import AROUND_STATION, cut_trees
from workshop.ski_lifts.line import BUILDS, PACE, lay_line, loop_around
from workshop.ski_lifts.stations import Stations
from workshop.ski_lifts.survey import CABLE_CAR, CHAIRLIFT, DRAG_LIFT, GONDOLA, read_lifts

FILE = ASSETS / "ski_lifts.json"
HIDDEN = 0.7  # share of a lift in the mountains that nobody surveyed, as no road sees them: beyond, it is left out
FAST = 6  # seats of the chairs that let go of the cable in the stations: the lift can run faster
SPEEDS = {GONDOLA: (3.5, 6.5), CABLE_CAR: (7.0, 10.0), CHAIRLIFT: (2.0, 5.5), DRAG_LIFT: (1.8, 3.8)}  # m/s
SPACINGS = {GONDOLA: (45, 110), CHAIRLIFT: (12, 60), DRAG_LIFT: (10, 30)}  # between two cabins or seats (m)


def main():
    stations, content, loops, pylons, outlines = Stations(), [], [], [], []
    for lift in read_lifts():
        if len(lift.pylons) < 3 or np.isnan(ground.altitude(lift.pylons[:, :2])).mean() > HIDDEN:
            continue
        line = lay_line(lift)
        ends = stations.of(lift, line, BUILDS[lift.kind].gauge)
        loops.append(loop_around(line.axis, BUILDS[lift.kind].gauge, [end.inside for end in ends]))
        pylons.append(line.pylons[:, :3])
        outlines += [end.outline(AROUND_STATION) for end in ends]
        content.append(_describe(lift, line, ends, loops[-1], stations.liveries.get(lift.name, ())))
    FILE.write_text(json.dumps(content, ensure_ascii=False, separators=(",", ":")))
    pylons, carriers = np.vstack(pylons), sum(lift["carriers"] for lift in content)
    print(f"{len(content)} lifts, {len(pylons)} pylons, {carriers} cabins, chairs and bars, ", end="")
    print("{} trees cut in {} tiles".format(*cut_trees(np.vstack(loops), pylons, outlines)))


def _describe(lift, line, ends, loop, livery):
    origin = np.array([*line.axis[0, :2], line.ends[0, 2]]).round()
    speed = _speed(lift)
    pylons = np.c_[
        _in_game(line.pylons[:, :3] - origin), line.pylons[:, 3], _turn(*line.headings.T), np.arctan(line.slopes)
    ]
    return dict(
        name=lift.name,
        kind=lift.kind,
        seats=lift.seats,
        speed=round(speed, 1),
        summer=lift.summer,
        gauge=BUILDS[lift.kind].gauge,
        carriers=_carriers(lift, len(loop) * PACE, speed),
        origin=_in_game(origin - (ORIGIN_EAST, ORIGIN_NORTH, 0)).tolist(),
        loop=_in_game(loop[:-1] - origin).round(2).ravel().tolist(),
        pylons=pylons.round(2).tolist(),
        stations=[_station(end, origin, cable) for end, cable in zip(ends, line.axis[[0, -1], 2], strict=True)],
        **dict(zip(("paint", "pylon_paint"), livery, strict=False)),
    )


def _speed(lift):
    slowest, fastest = SPEEDS[lift.kind]
    if lift.duration:
        return float(np.clip(lift.length / lift.duration, slowest, fastest))
    return fastest if lift.seats >= FAST else (slowest + fastest) / 2 if lift.kind != CHAIRLIFT else 2.3


def _carriers(lift, length, speed):
    if lift.kind == CABLE_CAR:
        return 2
    closest, furthest = SPACINGS[lift.kind]
    spacing = lift.seats * 3600 / lift.capacity * speed if lift.capacity else furthest
    return round(length / np.clip(spacing, closest, furthest))


def _station(end, origin, cable):
    return dict(
        style=end.style,
        colour=end.colour,
        place=_in_game(np.array([end.x, end.y, end.soil]) - origin).round(2).tolist(),
        turn=round(float(_turn(*end.outwards)), 3),
        size=[round(float(v), 2) for v in (end.width, end.height, end.length)],
        depth=round(float(end.soil - end.low), 2),
        cable=round(float(cable - end.soil), 2),
        **(dict(trim=end.trim) if end.trim else {}),
    )


def _in_game(places):
    """From x, y, altitude."""
    x, y, z = np.moveaxis(np.asarray(places, float), -1, 0)
    return np.stack([x, z, -y], -1)


def _turn(east, north):
    return np.arctan2(east, -np.asarray(north))


if __name__ == "__main__":
    main()
