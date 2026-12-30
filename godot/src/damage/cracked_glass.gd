class_name CrackedGlass
extends MeshInstance3D
## The cracks of a windscreen that has been hit, seen from inside and from outside (cracks.gdshader).


## key: of the car; layer: render layers of whoever sees it.
func _init(key: String, seen_by: int) -> void:
	mesh = WindscreenShape.new(key).mesh()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/cracks.gdshader")
	material.render_priority = 5  # over the glass of the model, under the drops of rain
	material_override = material
	layers = seen_by
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	hide()


func show_blows(blows: Array[Vector4]) -> void:
	visible = not blows.is_empty()
	var all := PackedVector4Array(blows)
	all.resize(Damage.MOST_BLOWS)
	(material_override as ShaderMaterial).set_shader_parameter("blows", all)
