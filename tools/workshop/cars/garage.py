"""Step "garage": the cars of the players, from the free models of Stunt Rally 3 (data/assets/garage).

Writes assets/garage/<car>.glb and its images (see car_images.py). Nodes: body, steering, wheel_front, wheel_rear,
brake; front towards +Z, left towards +X, ground at y = 0. The pieces of photos of uncertain origin (rear lights, dials,
underbody, tyres and brakes) are drawn again.

    uv run workshop garage [car ...]

Also writes the two buses of the valley, body only: <bus>.glb, <bus>_a.png and <bus>_f.png.
"""

import sys
from dataclasses import replace

import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from workshop import godot_import
from workshop.cars import bus_shape, glb, truck_bed
from workshop.cars.bus_drawing import BusDrawing
from workshop.cars.bus_models import BUSES
from workshop.cars.car_images import write_images
from workshop.cars.ogre import read_meshes
from workshop.cars.player_cars import COUPE, PLAYER_CARS
from workshop.paths import ASSETS, FREE_ASSETS

SOURCE = FREE_ASSETS / "garage"
DESTINATION = ASSETS / "garage"
PLANKS = FREE_ASSETS / "surfaces" / "brown_planks_03" / "diff.jpg"
HALF_TURN = np.diag([-1.0, 1, -1])  # around the vertical


def in_our_frame(mesh, car):
    turn = np.array(car.axes).T
    return replace(mesh, positions=mesh.positions @ turn - [0, car.ground, 0], normals=mesh.normals @ turn)


def pieces_of(mesh):
    """Number of the connected piece that each triangle belongs to."""
    corners = np.unique(np.round(mesh.positions * 400).astype(int), axis=0, return_inverse=True)[1].ravel()
    triangles = corners[mesh.triangles]
    count = corners.max() + 1
    links = np.r_[triangles[:, 0], triangles[:, 1]], np.r_[triangles[:, 1], triangles[:, 2]]
    graph = coo_matrix((np.ones(2 * len(triangles)), links), (count, count))
    return connected_components(graph, False)[1][triangles[:, 0]]


def part_of(mesh, chosen):
    """The chosen triangles, with only the vertices that they need."""
    kept, triangles = np.unique(mesh.triangles[chosen], return_inverse=True)
    return replace(
        mesh,
        positions=mesh.positions[kept],
        normals=mesh.normals[kept],
        uv=mesh.uv[kept],
        triangles=triangles.reshape(-1, 3),
    )


def take_steering_wheel(car, interior):
    """Separates the steering wheel from the interior: the connected pieces centred on the place given for this car.

    Returns its centre, its axes (as columns; y is that of the column) and the two meshes.
    """
    pieces = pieces_of(interior)
    expected = np.array(car.steering_wheel) - [0, car.ground, 0]
    chosen = np.zeros(len(interior.triangles), bool)
    for piece in range(pieces.max() + 1):
        corners = interior.positions[interior.triangles[pieces == piece]].reshape(-1, 3)
        if np.linalg.norm((corners.min(0) + corners.max(0)) / 2 - expected) < 0.03:
            chosen |= pieces == piece
    wheel = part_of(interior, chosen)
    points = wheel.positions
    centre = (points.min(0) + points.max(0)) / 2
    column = np.linalg.eigh(np.cov((points - points.mean(0)).T))[1][:, 0]  # the thinnest direction
    column *= np.sign(column[1] - column[2])
    side = np.array([1.0, 0, 0])
    side -= column * (side @ column)
    side /= np.linalg.norm(side)
    axes = np.c_[side, column, np.cross(side, column)]
    wheel = replace(wheel, positions=(points - centre) @ axes, normals=wheel.normals @ axes)
    return centre, axes, wheel, part_of(interior, ~chosen)


def file_of(car, part):
    return SOURCE / car.model / f"{car.model}_{part}.mesh"


def body_and_steering(car):
    """The nodes "body" and "steering"."""
    body = [replace(in_our_frame(mesh, car), material="paint") for mesh in read_meshes(file_of(car, "body"))]
    steering = None
    for mesh in read_meshes(file_of(car, "interior")):
        material = "lights" if "rear_lights" in mesh.material else "interior"
        mesh = replace(in_our_frame(mesh, car), material=material)
        if car.steering_wheel and material == "interior":
            centre, axes, wheel, mesh = take_steering_wheel(car, mesh)
            steering = glb.Node("steering", [wheel], glb.placed(centre, axes))
        body.append(mesh)
    body += [replace(in_our_frame(mesh, car), material="glass") for mesh in read_meshes(file_of(car, "glass"))]
    if car.flatbed:
        body += [truck_bed.bed(), *truck_bed.rear_lights()]
    return glb.Node("body", body), steering or borrowed_steering(car)


def borrowed_steering(car):
    """The steering wheel of the coupe, covered in black."""
    interior = in_our_frame(read_meshes(file_of(COUPE, "interior"))[0], COUPE)
    _, axes, wheel, _ = take_steering_wheel(COUPE, interior)
    return glb.Node("steering", [replace(wheel, material="leather")], glb.placed(car.borrowed_wheel, axes))


def wheels_and_brakes(car):
    turn = HALF_TURN if car.wheels_face_right else np.eye(3)
    places = [glb.placed([car.half_track, hub, axle], turn) for hub, axle in zip(car.hubs, car.axles, strict=True)]
    for side, place in zip(("front", "rear"), places, strict=True):
        file = file_of(car, f"wheel_{side}")
        meshes = read_meshes(file if file.exists() else file_of(car, "wheel"))
        parts = [replace(m, material="tyre" if "tire" in m.material else car.wheel_material) for m in meshes]
        yield glb.Node(f"wheel_{side}", parts, place)
    if file_of(car, "brake").exists():
        meshes = read_meshes(file_of(car, "brake"))
        yield glb.Node("brake", [replace(m, material=car.brake_material) for m in meshes], places[0])


def write_model(name, car):
    nodes = [*body_and_steering(car), *wheels_and_brakes(car)]
    glb.write(DESTINATION / f"{name}.glb", nodes)
    points = np.concatenate([p.positions for p in nodes[0].primitives])
    triangles = sum(len(p.triangles) for node in nodes for p in node.primitives)
    print(name, triangles, "triangles, from", points.min(0).round(2), "to", points.max(0).round(2))


def write_bus(name):
    glb.write(DESTINATION / f"{name}.glb", [glb.Node("body", [bus_shape.body(BUSES[name])])])
    colour, finish = BusDrawing(BUSES[name]).draw()
    colour.save(DESTINATION / f"{name}_a.png", compress_level=6)
    finish.resize((finish.width // 2, finish.height // 2), Image.BOX).save(DESTINATION / f"{name}_f.png")
    for image in ("a", "f"):
        godot_import.compressed_texture(DESTINATION / f"{name}_{image}.png")


def main():
    DESTINATION.mkdir(exist_ok=True)
    planks = DESTINATION / "planks.jpg"  # bed of the truck
    Image.open(PLANKS).resize((1024, 1024), Image.LANCZOS).save(planks, quality=90)
    for name in sys.argv[1:] or [*PLAYER_CARS, *BUSES]:
        if name in BUSES:
            write_bus(name)
            continue
        car = PLAYER_CARS[name]
        write_model(name, car)
        write_images(name, car, SOURCE / car.model, DESTINATION)
    for image in [*DESTINATION.glob("*_[cpf].png"), planks]:
        godot_import.compressed_texture(image)
