extends RefCounted
## Makes small packs of scenery, in the format of "workshop packs", and puts them on the web server of a test with their list.

const FORMAT := 5  ## of the list, see Packs.FORMAT
const UPDATE := "ba9876543210"  ## version of the part that an update adds
const UPDATED := "c0ffee000000"  ## version of the packs that received one more part
const BLOCK := 100000  ## (bytes)

var _server: RefCounted  ## a web_server.gd
var _folder: String  ## for the file being made


func _init(server: RefCounted, folder: String) -> void:
	_server = server
	_folder = folder


## A pack holding these files (path -> content).
func _pack(content: Dictionary) -> Dictionary:
	var raw_file := _folder.path_join("raw.pck")
	var packer := PCKPacker.new()
	packer.pck_start(raw_file)
	for path: String in content:
		packer.add_file_from_buffer(path, content[path])
	packer.flush()
	var raw := FileAccess.get_file_as_bytes(raw_file)
	var packed := "PVP1".to_ascii_buffer()
	for start in range(0, raw.size(), BLOCK):
		var block := raw.slice(start, start + BLOCK)
		var compressed := block.compress(FileAccess.COMPRESSION_ZSTD)
		var sizes := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
		sizes.encode_u32(0, block.size())
		sizes.encode_u32(4, compressed.size())
		packed.append_array(sizes)
		packed.append_array(compressed)
	return {bytes = packed, unpacked_size = raw.size()}


## Puts a pack on the server and returns its line in the list. description: what it says of itself.
func publish(key: String, version: String, content: Dictionary, description := {}) -> Dictionary:
	return {key = key, title = key, version = version, parts = [_publish_part(key, version, content, description)]}


## The same pack after an update that only brings these files.
func publish_update(pack: Dictionary, content: Dictionary, description := {}) -> Dictionary:
	return pack.merged({version = UPDATED, parts = pack.parts + [_publish_part(pack.key, UPDATE, content, description)]}, true)


func _publish_part(key: String, version: String, content: Dictionary, description: Dictionary) -> Dictionary:
	content["res://packs/%s-%s.json" % [key, version]] = JSON.stringify(description).to_utf8_buffer()
	var pack := _pack(content)
	var release := "scenery-%s" % version.left(2)
	var file := "%s-%s.pvp" % [key, version]
	_server.files["/%s/%s" % [release, file]] = pack.bytes
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(pack.bytes)
	return {release = release, version = version, file = file, size = pack.bytes.size(), unpacked = pack.unpacked_size, sha256 = hashing.finish().hex_encode()}


## more: other fields of the list.
func publish_list(lines: Array, more := {}) -> void:
	_server.files["/list.json"] = JSON.stringify({format = FORMAT, program = "", base = "", packs = lines}.merged(more, true)).to_utf8_buffer()
