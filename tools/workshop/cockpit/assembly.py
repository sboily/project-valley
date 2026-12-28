"""Puts the parts of a cockpit together, in Blender."""

import math

import bpy
from mathutils import Matrix, Vector

from workshop.cockpit import body, console, dashboard, doors, fittings, floor, mirrors, screens, seats, steering_wheel
from workshop.cockpit.model import CockpitModel


def build(spec):
    model = CockpitModel(steering_frame(spec.steering_wheel))
    lines = body.BodyLines(spec)
    dash = dashboard.Dashboard(spec, lines)
    body.roof(model, spec, lines)
    body.rear(model, spec, lines)
    dashboard.draw_dashboard(model, spec, dash)
    screens.cluster(model, spec)
    if spec.screen:
        screens.center_screen(model, spec)
    if spec.console:
        console.console(model, spec, dash)
    steering_wheel.steering_wheel(model, spec)
    steering_wheel.column(model, spec)
    doors.doors(model, spec, lines)
    floor.floor(model, spec, lines)
    seats.seats(model, spec)
    mirrors.mirrors(model, spec)
    mirrors.wipers(model, spec, lines)
    dashboard.vents(model, spec, dash)
    if spec.wheel_arches:
        floor.wheel_arches(model, spec, lines)
    if spec.grab_bar:
        fittings.grab_bar(model, spec, dash)
    if spec.radio:
        fittings.truck_dashboard(model, spec, dash)
    if spec.floor_levers:
        fittings.floor_levers(model, spec)
    return model


def steering_frame(wheel):
    """Place of the steering wheel in the car: x to the left, y along the column towards the driver, z upwards."""
    tilt = math.radians(wheel.tilt)
    x, y = Vector((1, 0, 0)), Vector((0, math.sin(tilt), -math.cos(tilt)))
    frame = Matrix((x, y, x.cross(y))).transposed().to_4x4()
    frame.translation = Vector(wheel.center)
    return frame


def apply_modifiers(model):
    """Turns the bevels and the thicknesses into real faces, and smooths the surfaces; sharp angles stay sharp."""
    bpy.context.view_layer.update()
    evaluated = bpy.context.evaluated_depsgraph_get()
    for part in model.parts:
        source = part.object.evaluated_get(evaluated)
        mesh = bpy.data.meshes.new_from_object(source, preserve_all_data_layers=True, depsgraph=evaluated)
        part.object.modifiers.clear()
        part.object.data = mesh
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        mesh.set_sharp_from_angle(angle=math.radians(part.smooth))
