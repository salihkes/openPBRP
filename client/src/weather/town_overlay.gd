# Lays the weather overlay on streamed buildings: a second pass on each opaque surface.
extends RefCounted

const META_EXPOSED := &"weather"
const DRESSED_PER_FRAME := 1

const WebSurface := preload("res://src/sky/web_surface.gd")

var _overlay: Material
var _coats: Array[Coat] = []
# A piece's own material -> its copy with the overlay as a second pass.
var _weathered := {}


class Coat:
	var mesh: MeshInstance3D
	# Surface number -> the material it shows in the weather.
	var materials := {}
	# Surface number -> the material it was given to show instead of its own, if any.
	var given := {}
	var is_worn := false


func _init(overlay: Material) -> void:
	_overlay = overlay


# Takes in the meshes of a piece that has just been placed.
func add(piece: Node3D) -> void:
	if not piece.get_meta(META_EXPOSED, true):
		return
	for mesh: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		_coats.append(_coat(mesh))


# Dresses the pieces within reach, a few each frame, and undresses the others. The viewer is in
# the scene's space; the reach is in metres, as a piece's own space is.
func update(eye: Vector3, reach: float) -> void:
	var left := DRESSED_PER_FRAME
	_coats = _coats.filter(func(coat: Coat) -> bool: return is_instance_valid(coat.mesh))
	for coat in _coats:
		if not coat.mesh.is_visible_in_tree():
			continue
		var is_near := _gap(coat.mesh, eye) < reach
		if is_near == coat.is_worn or (is_near and left == 0):
			continue
		left -= int(is_near)
		_wear(coat, is_near)


func undress_all() -> void:
	for coat in _coats:
		if coat.is_worn and is_instance_valid(coat.mesh):
			_wear(coat, false)


func _coat(mesh: MeshInstance3D) -> Coat:
	var coat := Coat.new()
	coat.mesh = mesh
	for surface in mesh.mesh.get_surface_count():
		var own := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
		if own != null and own.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			# Only where surfaces are given other materials to show is there any to keep.
			var keeps := WebSurface.is_needed()
			var given := mesh.get_surface_override_material(surface) if keeps else null
			coat.given[surface] = given
			coat.materials[surface] = _with_overlay(given, own)
	return coat


func _wear(coat: Coat, is_worn: bool) -> void:
	coat.is_worn = is_worn
	for surface: int in coat.materials:
		var material: Material = coat.materials[surface] if is_worn else coat.given[surface]
		coat.mesh.set_surface_override_material(surface, material)


# given is what the surface shows in place of its own material, where a renderer needs another.
func _with_overlay(given: Material, own: BaseMaterial3D) -> Material:
	if not _weathered.has(own):
		var copy: Material = (given if given != null else own).duplicate()
		copy.next_pass = _overlay
		_weathered[own] = copy
	return _weathered[own]


func _gap(mesh: MeshInstance3D, eye: Vector3) -> float:
	var box := mesh.get_aabb()
	var local := mesh.global_transform.affine_inverse() * eye
	return local.distance_to(local.clamp(box.position, box.end))
