class_name RoadBarrier
extends StaticBody3D
## A barrier across the road, with the French "road closed" sign.

const HEIGHT := 2.0  ## of what stops the cars (m)
const RED := Color(0.72, 0.03, 0.03)
const WHITE := Color(0.9, 0.9, 0.88)

static var _stripes: Texture2D


## place: middle of the road, in the frame of the parent; forward: horizontal, towards the closed side; width: of the road (m).
func _init(place: Vector3, forward: Vector3, width: float) -> void:
	collision_layer = Car.GROUND_LAYER
	transform = Transform3D(Basis.looking_at(forward, Vector3.UP), place)
	_add_boards(width)
	_add_sign()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, HEIGHT, 0.5)
	shape.shape = box
	shape.position.y = 0.8
	add_child(shape)


## Opened, it is neither seen nor felt.
func open(yes: bool) -> void:
	visible = not yes
	collision_layer = 0 if yes else Car.GROUND_LAYER


func is_open() -> bool:
	return collision_layer == 0


func _add_boards(width: float) -> void:
	var striped := StandardMaterial3D.new()
	striped.albedo_texture = _striped_picture()
	striped.uv1_triplanar = true
	striped.uv1_scale = Vector3(1.0, 5.0, 1.0)
	striped.roughness = 0.5
	var steel := _plain(Color(0.5, 0.51, 0.53), 0.45)
	for y: float in [0.55, 0.95]:
		_add_box(Vector3(width, 0.2, 0.05), Vector3(0, y, 0), striped)
	var posts := ceili(width / 2.0)
	for k in posts + 1:
		_add_box(Vector3(0.06, 1.1, 0.06), Vector3(lerpf(-width, width, float(k) / posts) * 0.49, 0.5, -0.06), steel)


func _add_sign() -> void:
	_add_box(Vector3(2.4, 0.9, 0.04), Vector3(0, 1.62, 0), _plain(Color(0.95, 0.62, 0.02), 0.5))
	var text := Label3D.new()
	text.text = "ROUTE\nBARRÉE"
	text.font = Look.bold(800)
	text.font_size = 96
	text.line_spacing = -22.0
	text.outline_size = 0
	text.pixel_size = 0.0036
	text.modulate = Color(0.03, 0.03, 0.03)
	text.position = Vector3(0, 1.62, 0.03)
	add_child(text)


static func _plain(colour: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	return material


func _add_box(size: Vector3, place: Vector3, material: Material) -> void:
	var piece := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	piece.mesh = box
	piece.material_override = material
	piece.position = place
	add_child(piece)


## Red and white, half a metre each.
static func _striped_picture() -> Texture2D:
	if _stripes == null:
		var picture := Image.create(16, 1, false, Image.FORMAT_RGB8)
		for x in 16:
			picture.set_pixel(x, 0, RED if x < 8 else WHITE)
		_stripes = ImageTexture.create_from_image(picture)
	return _stripes
