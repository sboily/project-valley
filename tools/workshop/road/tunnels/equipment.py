"""Light fittings of the tunnels, and safety equipment of the modern ones."""

import numpy as np

from workshop.road.structure import Paint, Section
from workshop.road.tunnels.shape import KERB_HEIGHT, MODERN, PAVEMENT, ROCK, SPRING_HEIGHT, VAULT_HEIGHT
from workshop.signs import panels
from workshop.signs.plates import Plates

BETWEEN_LAMPS = {ROCK: 16.0}  # m
BETWEEN_LAMPS_ELSEWHERE = 8.0  # m
STEEL = Paint("steel", False)
TRAY_HEIGHT = 3.34  # of the cable trays (m)
FAN_RADIUS = 0.44  # m
FAN_NARROWING = np.array([0.90, 1.0, 1.0, 1.0, 0.90])[:, None]  # of the tube, towards its mouths
FAN_WALL = 0.86  # inner radius / outer radius
VENTILATED_LENGTH = 500  # the shorter tunnels do without fans (m)


def hang_lamps(tunnel, look):
    """The real lights are created in the same places by the game (tunnel_lights.gd)."""
    step = BETWEEN_LAMPS.get(look, BETWEEN_LAMPS_ELSEWHERE)
    for rank in range(int(np.ceil((tunnel.start + 2) / step)), int((tunnel.end - 2) // step) + 1):
        along = rank * step
        wall = tunnel.frame(along).half_width + PAVEMENT
        if look == ROCK:
            side = 1 if rank % 2 else -1
            lamp = side * (wall - 0.42)
            tunnel.block_along("light_pole", along, side * (wall - 0.16), (3.72, 3.80), (0.05, 0.30))
            tunnel.block_along("lamp_warm", along, lamp, (3.44, 3.70), (0.13, 0.13))
            tunnel.block_along("light_pole", along, lamp, (3.70, 3.76), (0.17, 0.17))
            continue
        for offset in (-0.46 * wall, 0.46 * wall) if look == MODERN else (0.0,):
            vault = SPRING_HEIGHT + (VAULT_HEIGHT - SPRING_HEIGHT) * np.sqrt(max(0, 1 - (offset / wall) ** 2))
            top = vault - 0.06
            material = "lamp_white" if look == MODERN else "lamp_neutral"
            tunnel.block_along("light_pole", along, offset, (top - 0.15, top), (0.80, 0.19))
            tunnel.block_along(material, along, offset, (top - 0.19, top - 0.15), (0.74, 0.14))


def _lay_cable_trays(tunnel):
    along = np.arange(tunnel.start, tunnel.end + 0.1, 3.0)
    wall = tunnel.frames(along).half_width + PAVEMENT
    edge = wall * np.sqrt(1 - ((3.42 - SPRING_HEIGHT) / (VAULT_HEIGHT - SPRING_HEIGHT)) ** 2)
    low, high = TRAY_HEIGHT, 3.44
    for side in (1, -1):
        inner = side * (edge - 0.30)
        tunnel.band(STEEL, along, (inner, low), (side * (edge + 0.06), low), (0, -1))
        tunnel.band(STEEL, along, (inner, low), (inner, high), (-side, 0))
        tunnel.band(STEEL, along, (inner, high), (side * (edge + 0.02), high), (0, 1))


def _hang_evacuation_signs(tunnel, plates):
    """Distance to both exits, on both walls, every 64 m."""
    for along in np.arange(np.ceil((tunnel.start + 20) / 64) * 64 + 4, tunnel.end - 20, 64):
        frame = tunnel.frame(along)
        behind, ahead = (int(round(d / 10) * 10) for d in (along - tunnel.start, tunnel.end - along))
        to_wall = frame.left * (frame.half_width + PAVEMENT - 0.02)
        for wall, facing, distances in (
            (frame.place + to_wall, -frame.left, (behind, ahead)),
            (frame.place - to_wall, frame.left, (ahead, behind)),
        ):
            plates.hang(panels.evacuation(plates.atlas, *distances), wall, frame.altitude, facing, 1.25, 0.02)


def _place_call_posts(tunnel, plates):
    for along in np.arange(tunnel.start + 96, tunnel.end - 40, 192):
        frame = tunnel.frame(along)
        offset = -(frame.half_width + PAVEMENT - 0.17)
        tunnel.block_along("orange", along, offset, (KERB_HEIGHT, 2.25), (0.48, 0.19))
        place = frame.place + frame.left * (offset + 0.20)
        plates.hang("sos", place, frame.altitude, frame.left, 1.45, 0.02)


def _hang_fan(tunnel, along, offset):
    height = VAULT_HEIGHT - 0.92
    places = np.linspace(along - 1.8, along + 1.8, 5)
    angle = np.linspace(0, 2 * np.pi, 21)

    def tube(share):
        return (
            offset + FAN_RADIUS * FAN_NARROWING * np.cos(angle) * share,
            height + FAN_RADIUS * FAN_NARROWING * np.sin(angle) * share,
        )

    unrolled = angle * FAN_RADIUS
    tunnel.sheet(Paint("fan", False), places, Section(*tube(1.0), np.cos(angle), np.sin(angle), unrolled))
    tunnel.sheet(Paint("dark", False), places, Section(*tube(FAN_WALL), -np.cos(angle), -np.sin(angle), unrolled))
    mouth = FAN_RADIUS * 0.90 * FAN_WALL, FAN_RADIUS * 0.90
    for place, direction in ((places[0], -1), (places[-1], 1)):
        tunnel.ring("fan", place, direction, (offset, height), mouth)
    tunnel.block_along("dark", along, offset, (height - 0.13, height + 0.13), (1.5, 0.13))
    for shift in (-1.1, 1.1):
        hanger = height + FAN_RADIUS - 0.03, VAULT_HEIGHT - 0.1
        tunnel.block_along("steel", along + shift, offset, hanger, (0.03, 0.03))


def equip(tunnel, atlas):
    """Modern tunnels: cable trays, evacuation signs, emergency call posts, fans."""
    _lay_cable_trays(tunnel)
    plates = Plates(tunnel.tile_facets, tunnel.tile, atlas)
    _hang_evacuation_signs(tunnel, plates)
    _place_call_posts(tunnel, plates)
    if tunnel.length >= VENTILATED_LENGTH:
        for along in np.arange(tunnel.start + 84, tunnel.end - 60, 152):
            for side in (1, -1):
                _hang_fan(tunnel, along, 1.32 * side)
