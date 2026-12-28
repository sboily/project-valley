class_name Wheel
extends RefCounted
## A wheel of a car: its spring, the ground under it and how its tyre is deformed. running_gear.gd makes it work.

var rest: Vector3  ## place of its centre when the car stands still, in the axes of the car
var front: bool
var side: float  ## 1 on the left, -1 on the right
var radius: float
var drive_share: float  ## share of the engine torque sent to its axle

var turned := 0.0  ## angle already rolled (rad)
var omega := 0.0  ## rotation speed (rad/s)
var compression: float  ## upward travel from the lowest position (m)
var burden := 0.0  ## what it carries (N)

## The ground under it.
var contact := false
var point: Vector3
var normal: Vector3
var on_terrain := false
var looseness := 0.0  ## 0 on asphalt, a little gravel in car parks, 1 on earth
var snow := Vector2.ZERO  ## what makes it slide, what slows it down (0 to 1)
var water := 0.0  ## 0 on a dry road, 1 on a soaked one
var forwards: Vector3  ## direction in which it rolls, along the ground
var sideways: Vector3

## The tyre.
var bend_along := 0.0  ## how far the rubber is deformed (m)
var bend_across := 0.0
var speed_along := 0.0  ## of the ground under it (m/s)
var speed_across := 0.0
var limit := 0.0  ## the most it can hold (N)
var cornering := 0.0  ## share of that spent sideways (0 to 1)
var push_along := 0.0  ## force on the road, summed over the substeps (N)
var push_across := 0.0
var lateral := 0.0  ## sideways force of the last step (N)
var antilock := 1.0  ## 0 when the brakes let go completely
var brake_torque := 0.0


## Nothing under it: the tyre springs back.
func leave_ground() -> void:
	bend_along = 0.0
	bend_across = 0.0
	speed_along = 0.0
	speed_across = 0.0
	limit = 0.0
	cornering = 0.0


func stop() -> void:
	omega = 0.0
	bend_along = 0.0
	bend_across = 0.0


func is_rolling() -> bool:
	return contact and absf(speed_along) > 1.5
