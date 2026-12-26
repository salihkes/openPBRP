# Writes the meshes, solid shapes, lights and finishes of a table's scenes as plain arrays.
extends SceneTree

const TEXTURE_SLOTS := [
	"albedo_texture", "normal_texture", "emission_texture", "roughness_texture",
	"metallic_texture", "ao_texture", "orm_texture",
]
const SKIPPED_PROPERTIES := ["resource_name", "resource_path", "resource_local_to_scene", "script"]
const ARRAYS := {
	"position": Mesh.ARRAY_VERTEX, "normal": Mesh.ARRAY_NORMAL, "tangent": Mesh.ARRAY_TANGENT,
	"colour": Mesh.ARRAY_COLOR, "uv": Mesh.ARRAY_TEX_UV, "index": Mesh.ARRAY_INDEX,
}
const LIGHT_PROPERTIES := [
	"light_color", "light_energy", "light_specular", "omni_range", "omni_attenuation",
	"distance_fade_enabled", "distance_fade_begin", "distance_fade_length",
]
const KEY_LENGTH := 16

var _out := ""
var _plain := StandardMaterial3D.new()
var _surfaces := {}
var _surface_keys := {}
var _textures := {}
var _texture_keys := {}
var _blob: FileAccess


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	_out = args[1]
	# A texture stored inside a scene can only be written out again if its packed bytes are kept.
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	DirAccess.make_dir_recursive_absolute(_out.path_join("textures"))
	for source: Dictionary in table["sources"]:
		if not _export(source):
			quit(1)
			return
	_store(_out.path_join("surfaces.json"), {"surfaces": _surfaces, "textures": _textures})
	quit(0)


func _export(source: Dictionary) -> bool:
	var packed := load(source["scene"]) as PackedScene
	if packed == null:
		push_error("no scene at %s" % source["scene"])
		return false
	var root := packed.instantiate() as Node3D
	var report := {"groups": [], "shapes": [], "lights": []}
	_blob = FileAccess.open(_out.path_join(source["id"] + ".bin"), FileAccess.WRITE)
	_visit(root, _transform(source.get("transform", [])), report)
	_blob.close()
	root.free()
	_store(_out.path_join(source["id"] + ".json"), report)
	print("%s  %d groups  %d shapes  %d lights" % [
		source["id"], report["groups"].size(), report["shapes"].size(), report["lights"].size(),
	])
	return true


func _visit(node: Node, parent: Transform3D, report: Dictionary) -> void:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	if node is MeshInstance3D and node.mesh != null:
		report["groups"].append(_group(node, here))
	elif node is CollisionShape3D and node.shape is ConcavePolygonShape3D:
		var faces: PackedVector3Array = node.shape.get_faces()
		report["shapes"].append({
			"name": str(node.name), "transform": _numbers(here),
			"faces": _put(faces.to_byte_array()),
		})
	elif node is OmniLight3D:
		report["lights"].append(_light(node, here))
	for child in node.get_children():
		_visit(child, here, report)


func _group(node: MeshInstance3D, here: Transform3D) -> Dictionary:
	var surfaces := []
	for i in node.mesh.get_surface_count():
		surfaces.append(_surface(node.mesh.surface_get_arrays(i), node.get_active_material(i)))
	return {"name": str(node.name), "transform": _numbers(here), "surfaces": surfaces}


func _surface(arrays: Array, material: Material) -> Dictionary:
	var surface := {"surface": _surface_key(material)}
	for title: String in ARRAYS:
		var values: Variant = arrays[ARRAYS[title]]
		if values != null and not values.is_empty():
			surface[title] = _put(values.to_byte_array())
	return surface


func _light(node: OmniLight3D, here: Transform3D) -> Dictionary:
	var light := {"position": [here.origin.x, here.origin.y, here.origin.z]}
	for property: String in LIGHT_PROPERTIES:
		light[property] = var_to_str(node.get(property))
	return light


# [offset, bytes] of what was appended to the source's array file.
func _put(bytes: PackedByteArray) -> Array:
	var at := _blob.get_position()
	_blob.store_buffer(bytes)
	return [at, bytes.size()]


# A short name for a surface finish that is the same for every equal copy of it.
func _surface_key(material: Material) -> String:
	if material == null:
		return ""
	if _surface_keys.has(material):
		return _surface_keys[material]
	var record := _surface_record(material)
	var key := JSON.stringify(record, "", true).sha256_text().left(KEY_LENGTH)
	record["name"] = material.resource_name
	_surfaces[key] = record
	_surface_keys[material] = key
	return key


# Every stored value that differs from a plain material, textures named by their content.
func _surface_record(material: Material) -> Dictionary:
	var record := {"class": material.get_class(), "values": {}, "textures": {}}
	for property: Dictionary in material.get_property_list():
		var title: String = property["name"]
		if not property["usage"] & PROPERTY_USAGE_STORAGE or title in SKIPPED_PROPERTIES:
			continue
		var value: Variant = material.get(title)
		if value is Texture2D:
			record["textures"][title] = _texture_key(value)
		elif not value is Object and value != _plain.get(title):
			record["values"][title] = var_to_str(value)
	return record


func _texture_key(texture: Texture2D) -> String:
	if _texture_keys.has(texture):
		return _texture_keys[texture]
	var path := texture.resource_path
	var is_file := FileAccess.file_exists(path)
	var key := _content_key(texture, path if is_file else "")
	if not _textures.has(key):
		var target := _out.path_join("textures/%s.res" % key)
		if is_file:
			DirAccess.copy_absolute(path, target)
		else:
			ResourceSaver.save(texture, target, ResourceSaver.FLAG_COMPRESS)
		_textures[key] = {"colour": _mean_colour(texture)}
	_texture_keys[texture] = key
	return key


# Names a texture by its file's bytes, or by its pixels when it is stored inside a scene.
func _content_key(texture: Texture2D, file: String) -> String:
	if file != "":
		return FileAccess.get_sha256(file).left(KEY_LENGTH)
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(texture.get_image().get_data())
	return hashing.finish().hex_encode().left(KEY_LENGTH)


func _mean_colour(texture: Texture2D) -> Array:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	while image.get_width() > 1 or image.get_height() > 1:
		image.shrink_x2()
	var colour := image.get_pixel(0, 0)
	return [colour.r, colour.g, colour.b, colour.a]


# A transform from the twelve numbers a scene file writes, or no change without them.
func _transform(numbers: Array) -> Transform3D:
	if numbers.size() != 12:
		return Transform3D.IDENTITY
	var n := PackedFloat64Array(numbers)
	return Transform3D(
		Basis(Vector3(n[0], n[3], n[6]), Vector3(n[1], n[4], n[7]), Vector3(n[2], n[5], n[8])),
		Vector3(n[9], n[10], n[11])
	)


func _numbers(transform: Transform3D) -> Array:
	var b := transform.basis
	var o := transform.origin
	return [b.x.x, b.y.x, b.z.x, b.x.y, b.y.y, b.z.y, b.x.z, b.y.z, b.z.z, o.x, o.y, o.z]


func _store(path: String, value: Variant) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(value))
