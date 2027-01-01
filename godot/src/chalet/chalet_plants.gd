class_name ChaletPlants
## What grows around the chalet and along the way that climbs there: trees, shrubs, flowers, tufts of grass and rocks. They come
## with the game, like the chalet, and join those of the scenery when its tiles are dressed (tile_dresser.gd). Their places are in
## chalet_plants.bin: tests/chalet.gd chooses them and measures the ground under each one (tests/support/chalet_planter.gd).

enum {TREES, GARDEN, BUSHES, FLOWERS, GRASS, ROCKS}

const FILE := "res://src/chalet/chalet_plants.bin"
const FIELDS := 8  ## of 16 bits: x, height of the foot, z (cm, from the middle of the tile and from the floor of the chalet), turn
## (thousandths of a radian), height, width (thousandths), species, shade (thousandths)
const HALF := 256.0  ## of a tile (m)
const LARCH := 10  ## added to the species of a tree: a larch, which turns to gold, then stands bare
const SPECIES: Array[float] = [8.0, 9.0, 8.0, 10.0]  ## in each sheet, as plants.gd counts them
const SQUARE := 64.0  ## the grass is shown by squares of this side (m)
## Colour of each species, in the order of its sheet.
const TINTS: Array[Array] = [
	[Color(0.37, 0.46, 0.43), Color(0.48, 0.56, 0.48), Color(0.37, 0.46, 0.43), Color(0.37, 0.47, 0.42), Color(0.36, 0.46, 0.41), Color(0.46, 0.56, 0.45),
		Color(0.47, 0.56, 0.45), Color(0.47, 0.56, 0.45)],
	[Color(0.70, 0.79, 0.62), Color(0.74, 0.74, 0.74), Color(0.72, 0.76, 0.69), Color(0.8, 0.8, 0.8), Color(0.72, 0.72, 0.72), Color(0.69, 0.73, 0.69),
		Color(0.76, 0.76, 0.76), Color(0.77, 0.77, 0.77), Color(0.84, 0.76, 0.64)],
	[Color(0.69, 0.74, 0.72)],
	[Color(0.75, 0.75, 0.74)],
	[Color.WHITE],
	[Color(0.38, 0.40, 0.40)],
]

static var _rows: Dictionary = {}  ## name of a tile -> layer -> its plants


## To be called once, before the tiles are dressed: the background tasks only read.
static func prepare() -> void:
	if _rows.is_empty() and FileAccess.file_exists(FILE):
		var raw := FileAccess.get_file_as_bytes(FILE)
		_rows = bytes_to_var(raw.slice(4).decompress(raw.decode_u32(0), FileAccess.COMPRESSION_ZSTD))


## name: of the tile; kind: TREES, GARDEN, BUSHES or FLOWERS. Sixteen floats for each plant, as in the files of the scenery.
static func growing(name: String, kind: int) -> PackedFloat32Array:
	var found := PackedFloat32Array()
	for row in _all(name, kind):
		found.append_array(_placed(row))
		var species: int = row[6]
		var mark := 0.8 if kind == TREES and species >= LARCH else 0.5
		found.append_array(_tinted(kind, species % LARCH, row[7], (species % LARCH + mark) / SPECIES[kind]))
	return found


## Twelve floats for each tuft; one buffer for each square.
static func grass(name: String) -> Array[PackedFloat32Array]:
	var squares := {}
	for row in _all(name, GRASS):
		var square := Vector2i(floori(row[0] * 0.01 / SQUARE), floori(row[2] * 0.01 / SQUARE))
		if not squares.has(square):
			squares[square] = PackedFloat32Array()
		squares[square].append_array(_placed(row))
	var found: Array[PackedFloat32Array] = []
	found.assign(squares.values())
	return found


## Sixteen floats for each rock; one buffer for each model (props.gd). The last float of a large one: it stops the cars.
static func rocks(name: String) -> Array[PackedFloat32Array]:
	var found: Array[PackedFloat32Array] = []
	for model in Props.ROCKS:
		found.append(PackedFloat32Array())
	for row in _all(name, ROCKS):
		found[row[6]].append_array(_placed(row))
		found[row[6]].append_array(_tinted(ROCKS, 0, row[7], 1.0))
	return found


static func _all(name: String, kind: int) -> Array[PackedInt32Array]:
	var found: Array[PackedInt32Array] = []
	var raw: PackedByteArray = _rows.get(name, {}).get(kind, PackedByteArray())
	for at in range(0, raw.size(), FIELDS * 2):
		var row := PackedInt32Array()
		for field in FIELDS:
			row.append(raw.decode_s16(at + field * 2))
		found.append(row)
	return found


static func _placed(row: PackedInt32Array) -> PackedFloat32Array:
	var wide := Vector2.from_angle(row[3] * 0.001) * row[5] * 0.001
	var floor_height: float = ChaletSite.table().place[1]
	return [
		wide.x, 0.0, wide.y, row[0] * 0.01 + HALF, 0.0, row[4] * 0.001, 0.0, row[1] * 0.01 + floor_height, -wide.y, 0.0, wide.x, row[2] * 0.01 - HALF]


static func _tinted(kind: int, species: int, shade: int, last: float) -> PackedFloat32Array:
	var tint: Color = TINTS[kind][mini(species, TINTS[kind].size() - 1)] * (shade * 0.001)
	return [tint.r, tint.g, tint.b, last]
