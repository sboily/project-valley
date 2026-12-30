class_name Blow
extends RefCounted
## A blow that a car has received, in its own axes: see crash_sensor.gd, which feels it, and damage.gd, which draws the
## consequences.

var change := 0.0  ## of speed (m/s)
var push := Vector3.ZERO  ## which way the car was pushed, of length 1
var place := Vector3.ZERO  ## where the bodywork was hit (m)
var breadth := 0.0  ## of what it hit: hardly any for a post, that of the car for a wall (m)
