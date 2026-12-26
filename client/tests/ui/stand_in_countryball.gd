# Stands in for the real countryball in interface tests: a plain shape that records its look.
extends Node3D

const SHAPES := {"ball": Vector3(1.0, 1.0, 1.0), "cube": Vector3(0.9, 0.9, 0.9)}
const ITEM_HEIGHT := 0.25

var look := {}
var mood := ""


func is_fitting() -> bool:
	return false


func apply_look(wanted: Dictionary) -> void:
	look = wanted.duplicate(true)
	mood = wanted.get("mood", "")
	for child in get_children():
		child.free()
	var body := MeshInstance3D.new()
	body.mesh = SphereMesh.new() if wanted.get("shape") == "ball" else BoxMesh.new()
	body.scale = SHAPES.get(wanted.get("shape"), Vector3(1.2, 0.8, 0.6))
	var hue := hash(wanted.get("flag")) % 100 / 100.0
	body.material_override = _paint(Color.from_hsv(hue, 0.7, 0.9))
	add_child(body)
	_add_face()
	for i in wanted.get("items", []).size():
		_add_item(i)


func _paint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _add_face() -> void:
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = SphereMesh.new()
		eye.scale = Vector3.ONE * 0.2
		eye.position = Vector3(side * 0.18, 0.1, -0.45)
		eye.material_override = _paint(Color.WHITE)
		add_child(eye)


func _add_item(index: int) -> void:
	var item := MeshInstance3D.new()
	item.mesh = BoxMesh.new()
	item.scale = Vector3(0.6, ITEM_HEIGHT, 0.6)
	item.position.y = 0.5 + ITEM_HEIGHT * (index + 0.5)
	item.material_override = _paint(Color.BLACK)
	add_child(item)
