"""What describes a cockpit: dimensions and materials. The drawings themselves are in cockpit/drawings.

Frame of the car: x to the left, y up, z forwards, ground at y = 0 (m). Points are (x, y, z) on the left side unless
written otherwise; the other side is the same.
"""

from dataclasses import dataclass, field


@dataclass(frozen=True)
class Trim:
    """Material of each part; the names are those that the game knows (cockpit.gd). None: nothing there."""

    dashboard: str = "leather"
    banner: str = "carbon"  # band across the dashboard
    lower_dashboard: str = "leather"
    piping: str = "aluminium"
    collar: str = "aluminium"  # rings around the vents, the dials, the knobs
    pillar: str = "fabric_black"
    headliner: str = "fabric_black"
    door_top: str = "leather"
    door: str = "alcantara"
    door_bottom: str = "plastic"
    armrest: str = "leather"
    gaiter: str = "leather_smooth"  # of the gear lever, and grip of the handbrake
    knob: str = "leather_smooth"
    rim: str = "alcantara"
    rim_side: str = "leather_smooth"  # where the hands hold the steering wheel
    hub: str = "leather"
    steering_column: str = "plastic"
    seat: str = "alcantara"
    seat_side: str = "leather"
    seam: str | None = "seam"
    wheel_seam: str | None = "seam"
    pedals: str = "aluminium"
    mirror_shell: str = "paint"


@dataclass(frozen=True)
class Doors:
    front: float  # z of both ends
    rear: float
    armrest: tuple  # z of its front, of its rear


@dataclass(frozen=True)
class RearWindow:
    top: tuple  # upper corner
    bottom: tuple  # lower corner
    parcel_shelf: float  # z of its front


@dataclass(frozen=True)
class DashboardSpec:
    y: float  # of the edge, in the middle of the car
    z: float
    height: float
    half_width: float
    bulge: float  # how much the middle comes forward
    drop: float  # of both ends
    nose: float  # height of the padded edge
    banner: float  # height of the band
    roll: float  # how much both ends move away from the driver
    cushion: bool = True  # outline of the airbag of the passenger


@dataclass(frozen=True)
class ClusterSpec:
    center: tuple
    size: tuple  # of the image
    visor: float  # depth of the hood
    dials: tuple = ()  # x, y, radius of the rings around the dials, from the centre
    corner: float = 3.2  # power of the superellipse
    thickness: float = 0.016  # of the hood
    oval: bool = False  # the image follows the outline of the hood


@dataclass(frozen=True)
class ScreenSpec:
    """Screen in the middle of the dashboard."""

    center: tuple
    size: tuple
    stand: bool = True


@dataclass(frozen=True)
class Vent:
    x: float
    width: float
    height: float
    round: bool = False


@dataclass(frozen=True)
class ConsoleSpec:
    y: float
    half_width: float
    rear: float  # z of its end
    lever: float  # z of the gear lever
    climate_place: float = 0.24  # share of the height of the lower dashboard
    climate_panel: str = "gloss_black"
    top: str | None = None  # material; that of the banner by default
    push_buttons: bool = False  # in place of the gear lever
    lever_height: float = 0.11
    handbrake: bool = True
    cup_holders: bool = True


@dataclass(frozen=True)
class Spoke:
    angle: float  # degrees, anticlockwise from the left of the driver
    width_at_hub: float
    width_at_rim: float
    material: str


@dataclass(frozen=True)
class SteeringWheelSpec:
    center: tuple
    tilt: float  # degrees
    radius: float
    spokes: tuple
    rim: float = 0.0155  # radius of the rim itself
    flat_bottom: float = 0.0  # share of the radius cut off
    flat_top: float = 0.0
    thumb_rests: float = 0.0  # thickness (m)
    side: float = 34  # degrees covered by the material of the sides, up and down
    mark: str | None = None  # material of the mark at the top
    recess: float = -0.022  # depth of the hub
    cushion: tuple | None = None  # width and height of the airbag; without it, the button of a horn
    corner: float = 3.4  # power of the superellipse of the cushion
    controls: bool = True  # on the spokes
    paddles: str | None = None  # fixed to the "steering_wheel" or to the "column"
    stalks: bool = True
    column_length: float = 0.24


@dataclass(frozen=True)
class SeatsSpec:
    x: tuple  # of the front seats
    y: float  # height of the hips
    z: float  # front of the backrest
    bolster: float  # height of the sides of the cushions
    backrest: float = 0.60  # height
    rear: float | None = None  # z of the two seats at the back
    passengers: tuple = ()  # x, z of the seats behind a central driver
    bench: float | None = None  # half width of a single bench


@dataclass(frozen=True)
class MirrorsSpec:
    center: tuple  # of the inside mirror
    foot: tuple  # where it holds
    outside: tuple  # centre of the glass
    outside_size: tuple
    mount_point: tuple  # of the arm on the door
    size: tuple = (0.235, 0.062)
    foot_size: tuple = (0.06, 0.075, 0.02)
    corner: float = 3.6  # power of the superellipse of the outside glass


@dataclass(frozen=True)
class CockpitSpec:
    key: str
    eye: tuple  # of the driver: the same place as "head" in godot/src/car/garage.gd
    floor: float  # height
    windscreen_base: tuple  # from the middle to the pillar
    hoop: tuple  # from the foot of the windscreen to the rear window, along the pillar and then the roof
    pillar_widths: tuple  # at the foot of the hoop, at its corner, at its end
    header: float  # width of the beam above the windscreen
    belt: tuple  # top of the doors, from front to rear
    doors: Doors
    rear_window: RearWindow
    dashboard: DashboardSpec
    cluster: ClusterSpec
    steering_wheel: SteeringWheelSpec
    seats: SeatsSpec
    mirrors: MirrorsSpec
    trim: Trim = field(default_factory=Trim)
    dome: float = 0.028  # how much higher the roof is in its middle
    reach: float = 0.06  # how much further forward the roof goes in its middle
    middle_pillars: tuple = ()  # z, width
    screen: ScreenSpec | None = None
    vents: tuple = ()
    console: ConsoleSpec | None = None
    wipers: tuple = ()  # x of the foot, x of the end
    sun_visor: tuple | None = (0.31, 0.115)  # x, distance behind the windscreen
    dome_light: bool = True
    roof_handles: bool = False
    firewall: float = 0.42  # distance in front of the edge of the dashboard
    clutch_pedal: bool = True
    # specific to one car
    wheel_arches: tuple | None = None  # x of their inner side, z of their rear: they come in under the dashboard
    grab_bar: bool = False  # in front of the passenger of the off-roader
    radio: bool = False  # and the pull knobs of an old truck
    floor_levers: bool = False  # long gear lever and handbrake that come out of the floor
