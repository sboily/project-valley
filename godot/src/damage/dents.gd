class_name Dents
extends RefCounted
## The dents of a car: where, how deep, which way. The graphics card bends the bodywork, see shaders/dents.gdshaderinc.

const MOST := 8  ## as in the shader
const DEEPEST := 0.46  ## (m)
const DEPTH := 0.030  ## per m/s
const SAME_PLACE := 0.45  ## a blow this close to a dent makes it deeper (m)
const NARROW := 0.5  ## radius of the dent left by a post (m)
const WIDEST := 1.35
const FLAT := Vector3(1.0, 0.35, 1.0)  ## metal moves less upwards
## The shaders that can bend, and those that take the place of the others.
const ORDER := 0.1031  ## as in the shader, like all the figures of moved()
const BENDING: Array[String] = ["car_body", "garage", "car_glass", "turn_signal", "cracks"]
const REPLACED := {"plain": "car_part", "plain_double_sided": "car_part_double_sided"}


class Dent:
	var place := Vector3.ZERO  ## in the axes of the car (m)
	var push := Vector3.ZERO  ## which way the metal went, of length 1
	var depth := 0.0  ## (m)
	var radius := 0.0  ## (m)


var list: Array[Dent] = []


func clear() -> void:
	list.clear()


## Adds the depths of all the dents (m).
func total() -> float:
	return list.reduce(func(sum: float, dent: Dent) -> float: return sum + dent.depth, 0.0)


## The deepest one whose place is on that side of the car: +z the front, -x the right… (0 to 1).
func worst(side: Vector3, half_size: Vector2, middle: float) -> float:
	var found := 0.0
	for dent in list:
		var place := (dent.place - Vector3(0, 0, middle)) / Vector3(half_size.x, 1.0, half_size.y)
		var towards := Vector3(place.x, 0.0, place.z).dot(side)
		found = maxf(found, dent.depth / DEEPEST * smoothstep(0.35, 0.75, towards))
	return found


## force: of the blow, beyond what is harmless (m/s). Returns the dent it made, or made worse.
func add(blow: Blow, force: float) -> Dent:
	var depth := minf(0.02 + DEPTH * force, DEEPEST)
	var dent := _nearest(blow.place)
	if dent == null:
		dent = Dent.new()
		dent.place = blow.place
		dent.push = (blow.push * FLAT).normalized()
		list.append(dent)
	else:
		dent.push = (dent.push * dent.depth + blow.push * FLAT * depth).normalized()
	dent.depth = minf(dent.depth + depth * (0.6 if dent.depth > 0.0 else 1.0), DEEPEST)
	dent.radius = clampf(maxf(dent.radius, NARROW + blow.breadth * 0.35 + depth), NARROW, WIDEST)
	return dent


## The dent that this blow falls on; once there are as many as the shader can take, the nearest one.
func _nearest(place: Vector3) -> Dent:
	var nearest: Dent = null
	for dent in list:
		if nearest == null or dent.place.distance_to(place) < nearest.place.distance_to(place):
			nearest = dent
	return nearest if nearest and (list.size() == MOST or nearest.place.distance_to(place) < SAME_PLACE) else null


# ------------------------------------------------------------------ the bodywork

## Where a point of the car is now: same formulas as in shaders/dents.gdshaderinc, without the folds of the bonnet.
func moved(p: Vector3) -> Vector3:
	var movement := Vector3.ZERO
	var folds := 0.5 + 0.6 * _noise(p * 5.0 + Vector3.ONE * 40.0) + 0.35 * absf(_noise(p * 9.0 + Vector3.ONE * 90.0) - 0.5) * 2.0
	for dent in list:
		movement += dent.push * dent.depth * (1.0 - smoothstep(0.0, dent.radius, p.distance_to(dent.place))) * folds
	return p + movement


static func _noise(p: Vector3) -> float:
	var cell := p.floor()
	var f := p - cell
	f = f * f * (Vector3.ONE * 3.0 - 2.0 * f)
	var levels: Array[float] = []
	for z in 2:
		var near := lerpf(_random(cell + Vector3(0, 0, z)), _random(cell + Vector3(1, 0, z)), f.x)
		var far := lerpf(_random(cell + Vector3(0, 1, z)), _random(cell + Vector3(1, 1, z)), f.x)
		levels.append(lerpf(near, far, f.y))
	return lerpf(levels[0], levels[1], f.z)


static func _random(cell: Vector3) -> float:
	var c := cell * ORDER
	c -= c.floor()
	c += Vector3.ONE * c.dot(Vector3(c.z, c.y, c.x) + Vector3.ONE * 31.32)
	return fposmod((c.x + c.y) * c.z, 1.0)


## Every material under this node that will bend, once each part has the right shader. spared: what does not belong to the
## bodywork, such as the wheels.
static func materials_of(body: Node3D, spared: Array[Node3D]) -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or spared.any(func(other: Node3D) -> bool: return other == part or other.is_ancestor_of(part)):
			continue
		for i in part.mesh.get_surface_count():
			var material := part.get_active_material(i)
			while material is ShaderMaterial:
				if _can_bend(material):
					material.set_shader_parameter("dent_part", _place_in(body, part))
					found.append(material)
				material = material.next_pass
	return found


static func _can_bend(material: ShaderMaterial) -> bool:
	var shader := material.shader.resource_path.get_file().get_basename()
	if REPLACED.has(shader):
		material.shader = load("res://shaders/%s.gdshader" % REPLACED[shader])
		return true
	return shader in BENDING or shader in REPLACED.values()


static func _place_in(body: Node3D, part: Node3D) -> Transform3D:
	var place := part.transform
	var parent := part.get_parent() as Node3D
	while parent != body:
		place = parent.transform * place
		parent = parent.get_parent() as Node3D
	return place


func show_on(materials: Array[ShaderMaterial], broken_lamps: Vector2) -> void:
	var places := PackedVector4Array()
	var pushes := PackedVector4Array()
	for dent in list:
		var push := dent.push * dent.depth
		places.append(Vector4(dent.place.x, dent.place.y, dent.place.z, dent.radius))
		pushes.append(Vector4(push.x, push.y, push.z, dent.depth))
	places.resize(MOST)
	pushes.resize(MOST)
	for material in materials:
		material.set_shader_parameter("dent_places", places)
		material.set_shader_parameter("dent_pushes", pushes)
		material.set_shader_parameter("dent_count", list.size())
		material.set_shader_parameter("broken_lamps", broken_lamps)
