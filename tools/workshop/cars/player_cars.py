"""The free models of the garage: where to find the wheels, the steering wheel and the lamps in each of them.

Frame of the models: front towards +Z, left towards +X, metres. Areas of an image: left, top, right, bottom, as shares
of its width and height.
"""

from collections.abc import Callable
from dataclasses import dataclass
from functools import partial

from workshop.cars.drawn_images import (
    AMBER,
    CLEAR,
    PALE_AMBER,
    dials,
    lying_tread,
    plain,
    rear_light,
    tyre_with_disc,
    tyre_with_tread,
    underbody,
)

UPRIGHT = (1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0)
ON_ITS_SIDE = (0.0, 0.0, -1.0), (0.0, -1.0, 0.0), (-1.0, 0.0, 0.0)  # stored on its back and sideways


@dataclass(frozen=True)
class Patch:
    """A piece of image drawn again."""

    area: tuple
    draw: Callable  # (width, height) -> image


@dataclass(frozen=True)
class PlayerCar:
    model: str  # folder and beginning of the files of the original
    ground: float  # height of the ground in the model
    half_track: float
    axles: tuple  # place of the front one, of the rear one
    hubs: tuple  # height of the centre of the front wheels, of the rear ones
    axes: tuple = UPRIGHT  # rotation that puts the model in our frame
    steering_wheel: tuple | None = None  # about its centre, in the model
    borrowed_wheel: tuple | None = None  # for a model without a steering wheel: where to put that of the coupe
    wheels_face_right: bool = True  # outer side of the wheels of the model
    flatbed: bool = False  # the bed of the truck is missing from the model
    # images
    single_image: bool = False  # the same for the body, the interior and the wheels
    wheel_image: str = "wheel"  # end of the name of the file
    wheel_material: str = "wheel"
    brake_material: str = "brake"
    interior_patches: tuple = ()
    wheel_patches: tuple = ()
    # lamps, as areas of the image of the interior
    red_lights: tuple = ()
    amber_lights: tuple = ()
    headlights: tuple = ()
    rear_light_glasses: tuple = ()  # for a model whose rear lights have an image of their own, which is drawn here


COUPE = PlayerCar(
    model="XZ",
    ground=-0.775,
    half_track=0.83,
    axles=(1.545, -1.17),
    hubs=(0.33, 0.33),
    steering_wheel=(0.394, 0.028, 0.437),
    wheel_image="Tire",
    brake_material="wheel",
    interior_patches=(
        Patch((0.5, 0.068, 1, 0.25), partial(rear_light, glasses=((0.42, 0.62, AMBER), (0.62, 0.72, CLEAR)))),
        Patch((0, 0.83, 0.313, 1), underbody),
        Patch((0.495, 0.915, 0.645, 1), dials),
    ),
    wheel_patches=(
        Patch((0, 0, 0.5, 0.5), tyre_with_disc),
        Patch((0, 0.785, 1, 1), lying_tread),
        Patch((0.12, 0.55, 0.92, 0.72), partial(plain, colour=(150, 14, 18))),
    ),
    red_lights=((0.5, 0.07, 1.0, 0.25),),
    headlights=((0.845, 0.78, 0.91, 0.85),),
)
V12 = PlayerCar(
    model="YG",
    ground=-0.862,
    half_track=0.80,
    axles=(1.165, -1.245),
    hubs=(0.334, 0.35),
    borrowed_wheel=(0.37, 0.79, 0.30),
    single_image=True,
    wheel_material="interior",
    brake_material="interior",
    red_lights=((0.60, 0.272, 0.83, 0.405),),
    headlights=((0.696, 0.262, 0.719, 0.302),),
)
HATCHBACK = PlayerCar(
    model="S8",
    ground=-0.862,
    half_track=0.80,
    axles=(1.262, -1.336),
    hubs=(0.33, 0.33),
    axes=ON_ITS_SIDE,
    steering_wheel=(0.394, 0.028, 0.438),
    interior_patches=(
        Patch((0.005, 0.775, 0.445, 0.992), underbody),
        Patch((0.605, 0.693, 0.705, 0.752), dials),
        Patch((0.34, 0.56, 0.42, 0.64), partial(plain, colour=(120, 122, 126))),
    ),
    wheel_patches=(Patch((0, 0, 0.5, 0.5), tyre_with_tread),),
    red_lights=((0.9, 0.86, 0.995, 0.93), (0.86, 0.93, 0.995, 0.995)),
    amber_lights=((0.74, 0.86, 0.89, 1),),
    headlights=((0.245, 0.42, 0.385, 0.60),),
    rear_light_glasses=((0.0, 0.16, CLEAR), (0.16, 0.30, PALE_AMBER)),
)
OFFROAD = PlayerCar(
    model="LK4",
    ground=-0.835,
    half_track=0.80,
    axles=(1.315, -1.215),
    hubs=(0.415, 0.415),
    borrowed_wheel=(0.385, 1.13, 0.36),
    red_lights=((0.435, 0, 0.64, 0.17),),
    amber_lights=((0.22, 0, 0.43, 0.13), (0.88, 0, 1, 0.13)),
    headlights=((0.645, 0.02, 0.88, 0.13),),
)
TRUCK = PlayerCar(
    model="OT",
    ground=-0.625,
    half_track=0.88,
    axles=(1.265, -2.53),
    hubs=(0.495, 0.495),
    steering_wheel=(0.391, 0.969, 0.471),
    wheels_face_right=False,
    flatbed=True,
)
PLAYER_CARS = {"v12": V12, "coupe": COUPE, "hatchback": HATCHBACK, "offroad": OFFROAD, "truck": TRUCK}
