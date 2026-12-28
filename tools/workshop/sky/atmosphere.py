"""Scattering of sunlight in the air: molecules (Rayleigh), aerosols (Mie), ozone, and light scattered several times.

After Sébastien Hillaire, "A Scalable and Production Ready Sky and Atmosphere Rendering Technique" (2020). sky.gdshader
does the same computation as sky_light() for each pixel, and reads the two tables of atmosphere.bin; light.json holds
the colours of the sun, of the ambient light and of the horizon for each height of the sun.

Lengths in km. Directions are seen from a point of the air: "height" is the sine of the angle above the horizon,
"altitude" the distance to the ground, "radius" the distance to the centre of the Earth.
"""

import json

import numpy as np
from scipy.ndimage import map_coordinates

EARTH, AIR = 6371.0, 100.0  # radius, thickness
# share of the light lost per km at sea level; aerosols: mountain air, clearer than average
RAYLEIGH = np.array([5.802, 13.558, 33.1]) * 1e-3
AEROSOL_SCATTERING, AEROSOL_ABSORPTION = 3.996e-3 * 0.55, 4.40e-3 * 0.55
OZONE = np.array([0.650, 1.881, 0.085]) * 1e-3
GROUND_ALBEDO = 0.3
SUNLIGHT_SIZE, SCATTERED_SIZE = (256, 64), (32, 32)  # of the two tables: heights of the sun, altitudes
VALLEY, SUMMITS = 1.5, 3.5  # altitudes at which light.json gives the colour of the sun
LOWEST_SUN = -20  # degrees


# ---------------------------------------------------------------- the air
def _densities(altitude):
    """Of the molecules, the aerosols and the ozone: 1 at their densest."""
    return np.exp(-altitude / 8.0), np.exp(-altitude / 1.2), np.maximum(0, 1 - np.abs(altitude - 25) / 15)


def _extinction(altitude):
    air, aerosols, ozone = _densities(altitude)
    aerosols = aerosols * (AEROSOL_SCATTERING + AEROSOL_ABSORPTION)
    return air[..., None] * RAYLEIGH + aerosols[..., None] + ozone[..., None] * OZONE


def _scattering(altitude):
    air, aerosols, _ = _densities(altitude)
    return air[..., None] * RAYLEIGH + aerosols[..., None] * AEROSOL_SCATTERING


def _rayleigh_phase(cosine):
    return 3 / (16 * np.pi) * (1 + cosine * cosine)


def _aerosol_phase(cosine, g=0.8):
    """Aerosols send most of the light forwards: halo around the sun."""
    forward = np.power(1 + g * g - 2 * g * cosine, 1.5)
    return 3 / (8 * np.pi) * (1 - g * g) * (1 + cosine * cosine) / ((2 + g * g) * forward)


# ---------------------------------------------------------------- a ray in a round atmosphere
def _to_space(radius, height):
    return -radius * height + np.sqrt(np.maximum(radius * radius * (height * height - 1) + (EARTH + AIR) ** 2, 0))


def _to_ground(radius, height):
    return -radius * height - np.sqrt(np.maximum(radius * radius * (height * height - 1) + EARTH**2, 0))


def _meets_ground(radius, height):
    return (height < 0) & (radius * radius * (height * height - 1) + EARTH**2 >= 0)


def _length(radius, height):
    return np.where(_meets_ground(radius, height), _to_ground(radius, height), _to_space(radius, height))


def _radius_after(radius, height, distance):
    return np.sqrt(radius * radius + distance * distance + 2 * radius * distance * height)


# ---------------------------------------------------------------- tables
def _altitudes(count):
    """Closer together near the ground."""
    return ((np.arange(count) + 0.5) / count) ** 2 * AIR


def _read(table, altitude, column):
    row = np.sqrt(np.clip(altitude / AIR, 0, 1)) * table.shape[0] - 0.5
    return np.stack([map_coordinates(table[..., k], [row, column], order=1, mode="nearest") for k in range(3)], -1)


def _read_sunlight(table, altitude, sun_height):
    column = (np.sign(sun_height) * np.sqrt(np.abs(sun_height)) + 1) / 2 * table.shape[1] - 0.5
    return _read(table, altitude, column)


def _read_scattered(table, altitude, sun_height):
    return _read(table, altitude, (sun_height * 0.5 + 0.5) * table.shape[1] - 0.5)


def sunlight_table(steps=200):
    """Share of the sunlight that reaches each altitude, for each height of the sun: more of them near the horizon."""
    columns, rows = SUNLIGHT_SIZE
    across = (np.arange(columns) + 0.5) / columns * 2 - 1
    height, altitude = np.meshgrid(np.sign(across) * across**2, _altitudes(rows))
    radius = EARTH + altitude
    length = _to_space(radius, height)
    lost = np.zeros((rows, columns, 3))
    for k in range(steps):
        here = np.maximum(_radius_after(radius, height, length * (k + 0.5) / steps) - EARTH, 0)
        lost += _extinction(here) * (length / steps)[..., None]
    return np.where(_meets_ground(radius, height)[..., None], 0, np.exp(-lost))


def scattered_table(sunlight, directions=64, steps=24):
    """Light scattered several times, taken as the same in all directions, for each height of the sun and altitude."""
    columns, rows = SCATTERED_SIZE
    sun_height, altitude = np.meshgrid((np.arange(columns) + 0.5) / columns * 2 - 1, _altitudes(rows))
    radius, sun_side = EARTH + altitude, np.sqrt(1 - sun_height**2)
    light, scattered_again = np.zeros((rows, columns, 3)), np.zeros((rows, columns, 3))
    for k in range(directions):  # spread evenly on a sphere: Fibonacci spiral
        height = 1 - 2 * (k + 0.5) / directions
        side = np.sqrt(1 - height * height) * np.cos(k * 2.399963)
        cosine = side * sun_side + height * sun_height
        length, left = _length(radius, height), np.ones((rows, columns, 3))
        for i in range(steps):
            distance = length * (i + 0.5) / steps
            there = _radius_after(radius, height, distance)
            altitude = np.maximum(there - EARTH, 0)
            sun_there = (radius * sun_height + distance * cosine) / there
            scattering, extinction = _scattering(altitude), _extinction(altitude)
            kept = np.exp(-extinction * (length / steps)[..., None])
            share = left * (1 - kept) / extinction
            sun = _read_sunlight(sunlight, altitude, sun_there)
            light += share * scattering * sun / (4 * np.pi) / directions
            scattered_again += share * scattering / directions
            left = left * kept
        sun_there = (radius * sun_height + length * cosine) / _radius_after(radius, height, length)
        ground = (
            _meets_ground(radius, height)[..., None] * left * _read_sunlight(sunlight, np.zeros_like(cosine), sun_there)
        )
        light += ground * np.maximum(sun_there, 0)[..., None] * GROUND_ALBEDO / np.pi / directions
    return light / (1 - scattered_again)


# ---------------------------------------------------------------- the sky
def sky_light(sunlight, scattered, view, sun, altitude=VALLEY, steps=32):
    """Radiance of the sky in the directions `view`, for a sun that gives 1 outside the atmosphere. y is up."""
    radius, height = EARTH + altitude, view[..., 1]
    cosine = (view * sun).sum(-1)
    length = _length(radius, height)
    left, light = np.ones(view.shape), np.zeros(view.shape)
    start = 0.0
    for k in range(steps):  # shorter steps near the eye
        end = ((k + 1) / steps) ** 2
        step, distance = length * (end - start), length * (start + end) / 2
        start = end
        there = _radius_after(radius, height, distance)
        here = np.maximum(there - EARTH, 0)
        sun_height = (radius * sun[1] + distance * cosine) / there
        air, aerosols, _ = _densities(here)
        extinction = _extinction(here)
        kept = np.exp(-extinction * step[..., None])
        aerosols = aerosols * _aerosol_phase(cosine) * AEROSOL_SCATTERING
        towards_eye = (air * _rayleigh_phase(cosine))[..., None] * RAYLEIGH + aerosols[..., None]
        once = towards_eye * _read_sunlight(sunlight, here, sun_height)
        several_times = _read_scattered(scattered, here, sun_height) * _scattering(here)
        light += left * (1 - kept) / extinction * (once + several_times)
        left = left * kept
    return light


class _Dome:
    """Directions all over the sky, every 5 degrees up and every 10 degrees around."""

    def __init__(self):
        up, around = np.radians(np.arange(2.5, 90, 5)), np.radians(np.arange(5, 360, 10))
        up, around = np.meshgrid(up, around, indexing="ij")
        self.directions = np.stack([np.cos(up) * np.sin(around), np.sin(up), np.cos(up) * np.cos(around)], -1)
        weights = np.sin(up) * np.cos(up)  # as seen by a flat ground
        self.weights = weights / weights.sum()


def _colours(sunlight, scattered, dome, degrees):
    """Row of light.json for one height of the sun."""
    height, side = np.sin(np.radians(degrees)), np.cos(np.radians(degrees))
    light = sky_light(sunlight, scattered, dome.directions, np.array([0, height, side]))
    average, horizon = (light * dome.weights[..., None]).sum((0, 1)), light[0].mean(0)
    valley, summits = (
        _read_sunlight(sunlight, np.array([altitude]), np.array([height]))[0] for altitude in (VALLEY, SUMMITS)
    )
    return [float(f"{value:.4g}") for value in (*valley, *average, *horizon, *summits)]


def _bytes(table):
    """Four numbers per cell, as the graphics card wants them."""
    return np.dstack([table, np.ones(table.shape[:2])]).astype("<f4").tobytes()


def save_atmosphere(folder):
    sunlight = sunlight_table()
    scattered = scattered_table(sunlight)
    (folder / "atmosphere.bin").write_bytes(_bytes(sunlight) + _bytes(scattered))
    dome = _Dome()
    light = {
        "from": LOWEST_SUN,
        "columns": "sun, average sky, horizon, sun at 3500 m (red, green, blue), one degree per row",
        "table": [_colours(sunlight, scattered, dome, degrees) for degrees in range(LOWEST_SUN, 91)],
    }
    (folder / "light.json").write_text(json.dumps(light, ensure_ascii=False))
