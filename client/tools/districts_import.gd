# Builds the scenes, finishes and textures of a baked plan into this project's content packs.
extends SceneTree

const LONGEST_SIDE := 2048
const COLUMNS := {
	"position": Mesh.ARRAY_VERTEX, "normal": Mesh.ARRAY_NORMAL, "tangent": Mesh.ARRAY_TANGENT,
	"colour": Mesh.ARRAY_COLOR, "uv": Mesh.ARRAY_TEX_UV, "index": Mesh.ARRAY_INDEX,
}
const MESH_NAME := "Mesh"
const BODY_NAME := "Solid"

var _blob: FileAccess
var _finishes := {}


func _init() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/plan.json"))
	_blob = FileAccess.open(folder + "/plan.bin", FileAccess.READ)
	# Without its packed bytes kept, a texture made here would be saved empty.
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	for pack: String in plan["packs"]:
		DirAccess.make_dir_recursive_absolute("res://content/" + pack)
	DirAccess.make_dir_recursive_absolute(plan["outlines"])
	var ok := true
	for texture: Dictionary in plan["textures"]:
		ok = ok and _store_texture(texture)
	for finish: String in plan["finishes"]:
		ok = ok and _store_finish(finish, plan["finishes"][finish])
	for piece: Dictionary in plan["pieces"]:
		ok = ok and _store_piece(piece)
	print("%d textures, %d finishes, %d pieces" % [
		plan["textures"].size(), plan["finishes"].size(), plan["pieces"].size(),
	])
	quit(0 if ok else 1)


# Stores the texture again with loss and no larger than the longest side allowed.
func _store_texture(entry: Dictionary) -> bool:
	var source := load(entry["from"]) as Texture2D
	if source == null:
		push_error("no texture at %s" % entry["from"])
		return false
	var image := source.get_image()
	if image.is_compressed():
		image.decompress()
	var longest := maxi(image.get_width(), image.get_height())
	if longest > LONGEST_SIDE:
		var shrink := float(LONGEST_SIDE) / longest
		image.resize(
			roundi(image.get_width() * shrink), roundi(image.get_height() * shrink),
			Image.INTERPOLATE_LANCZOS
		)
	image.generate_mipmaps()
	var texture := PortableCompressedTexture2D.new()
	texture.create_from_image(
		image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, entry["quality"]
	)
	return ResourceSaver.save(texture, entry["file"]) == OK


func _store_finish(key: String, entry: Dictionary) -> bool:
	var material := StandardMaterial3D.new()
	material.resource_name = entry["name"]
	for property: String in entry["values"]:
		material.set(property, str_to_var(entry["values"][property]))
	for slot: String in entry["textures"]:
		material.set(slot, load(entry["textures"][slot]))
	if ResourceSaver.save(material, entry["file"]) != OK:
		return false
	_finishes[key] = load(entry["file"])
	return true


func _store_piece(piece: Dictionary) -> bool:
	var root := Node3D.new()
	root.name = piece["name"]
	root.position = Vector3(piece["origin"][0], piece["origin"][1], piece["origin"][2])
	if not piece["surfaces"].is_empty():
		_own(_mesh_instance(piece["surfaces"]), root)
	if piece.has("faces"):
		var body := _own(_body(piece["faces"]), root)
		_own(body.get_child(0), root)
	for light: Dictionary in piece["lights"]:
		_own(_light(light), root)
	var packed := PackedScene.new()
	# Stored plain: the server sends each pack compressed whole, which packs far smaller.
	var ok := packed.pack(root) == OK and ResourceSaver.save(packed, piece["file"]) == OK
	root.free()
	return ok


func _own(node: Node, root: Node) -> Node:
	if node.get_parent() == null:
		root.add_child(node, true)
	node.owner = root
	return node


func _mesh_instance(surfaces: Array) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for surface: Dictionary in surfaces:
		var flags := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if surface["packed"] else 0
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(surface), [], {}, flags)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _finishes[surface["finish"]])
	var instance := MeshInstance3D.new()
	instance.name = MESH_NAME
	instance.mesh = mesh
	return instance


func _arrays(surface: Dictionary) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	for column: String in COLUMNS:
		if surface.has(column):
			arrays[COLUMNS[column]] = _column(column, surface[column])
	return arrays


func _column(column: String, span: Array) -> Variant:
	_blob.seek(int(span[0]))
	var bytes := _blob.get_buffer(int(span[1]))
	match column:
		"position", "normal":
			return bytes.to_vector3_array()
		"tangent":
			return bytes.to_float32_array()
		"colour":
			return bytes.to_color_array()
		"uv":
			return bytes.to_vector2_array()
	return bytes.to_int32_array()


func _body(span: Array) -> StaticBody3D:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_column("position", span))
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.name = BODY_NAME
	body.add_child(holder, true)
	return body


func _light(entry: Dictionary) -> OmniLight3D:
	var light := OmniLight3D.new()
	for property: String in entry:
		if property != "position":
			light.set(property, str_to_var(entry[property]))
	light.position = Vector3(entry["position"][0], entry["position"][1], entry["position"][2])
	return light
