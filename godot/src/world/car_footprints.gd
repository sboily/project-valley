class_name CarFootprints
extends RefCounted
## Tells the grass, shrub and snow shaders where the players' cars are (shaders/under_car.gdshaderinc), so that nothing
## grows through them.

const FAR_AWAY := Transform3D(Basis.IDENTITY, Vector3(0.0, -1e6, 0.0))

var slots: Array[Transform3D] = [FAR_AWAY, FAR_AWAY]  ## as the shaders know them


## Every frame, with the cars as they are seen in this frame.
func update(players: Array[Player]) -> void:
	for k in slots.size():
		var parameter := "car_%d" % (k + 1)
		var place := FAR_AWAY
		if k < players.size():
			var car := players[k].car
			place = car.get_global_transform_interpolated().translated_local(Vector3(0.0, 0.0, car.middle))
			if place != slots[k]:
				RenderingServer.global_shader_parameter_set(parameter + "_size", Vector4(car.half_size.x, car.half_size.y, 0.0, 0.0))
		if place != slots[k]:
			slots[k] = place
			RenderingServer.global_shader_parameter_set(parameter, Projection(place.affine_inverse()))
