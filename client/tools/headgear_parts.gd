# Brims, stamped badges, studs and the peaked cap that service headwear is built from.
extends "res://tools/wearable.gd"

const Service := preload("res://tools/service_colours.gd")
const BADGE := -1.0
const AROUND := 40
const BRASS := "#e7b84a"
const GILT := "#ffdc78"
const DOME := [
	[1.92, 0.0, 1.0], [1.95, 0.16, 0.9], [1.92, 0.34, 0.66], [1.87, 0.5, 0.5],
	[1.8, 0.66, 0.35], [1.7, 0.81, 0.25], [1.56, 0.96, 0.16], [1.39, 1.08, 0.07],
	[1.18, 1.185, 0.0], [0.95, 1.26, 0.0], [0.73, 1.32, 0.0], [0.52, 1.36, 0.0],
	[0.3, 1.39, 0.0], [0.0, 1.4, 0.0],
]


func _node_names(_item: String) -> Dictionary:
	var names := NODE_NAMES.duplicate()
	names[BADGE] = "Insignia"
	return names


func _add_mesh(root: Node3D, part: String, mesh: Mesh, ink: float) -> void:
	super(root, part, mesh, BARE if ink == BADGE else ink)


func _disc(
	at: Transform3D, colour: String, radius: float, depth: float, ink := BADGE, height := 0.04
) -> void:
	var axis := at.rotated_local(Vector3.RIGHT, -PI * 0.5)
	_solid(colour, axis, ink).lathe([
		[0.0, depth - height], [radius, depth - height], [radius, depth],
		[radius * 0.92, depth + 0.01], [0.0, depth + 0.01],
	], 20)


# A brim's third coordinate weights the flare and dip at each angle round the cap.
func _brim(solid: Solid, profile: Array, shape: Callable) -> void:
	var base := solid.points.size()
	solid.lathe(profile, AROUND)
	for i in AROUND:
		var angle := PI - TAU * i / AROUND
		var bend: Vector2 = shape.call(angle)
		var shift := _level(angle) * bend.x + Vector3.UP * bend.y
		for j in profile.size():
			solid.points[base + j * AROUND + i] += shift * profile[j][2]


# A small stamped badge, with the relief following the curve of the shell.
func _stamp(solid: Solid, outline: Array, curve := 0.0, depth := 0.055) -> void:
	var face := PackedVector2Array()
	var back := PackedInt32Array()
	var front := PackedInt32Array()
	for step: Array in outline:
		var point := Vector3(step[0], step[1], step[0] * step[0] * curve)
		face.append(Vector2(point.x, point.y))
		back.append(solid.at(point))
		front.append(solid.at(point + Vector3.FORWARD * depth, Vector3.FORWARD))
	var triangles := Geometry2D.triangulate_polygon(face)
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		solid.tri(front[a], front[b], front[c], Vector3.FORWARD)
		solid.tri(back[a], back[b], back[c], Vector3.BACK)
	var outside := -1.0 if Geometry2D.is_polygon_clockwise(face) else 1.0
	for i in face.size():
		var edge := face[i] - face[i - 1]
		solid.quad(front[i - 1], front[i], back[i], back[i - 1],
				Vector3(edge.y, -edge.x, 0.0) * outside)


func _stud(at: Transform3D, radius: float, colour: String, inset: String) -> void:
	_solid(colour, at, FINE).lathe([
		[0.0, -0.055], [radius, -0.055], [radius, 0.025], [radius * 0.84, 0.05], [0.0, 0.05],
	], 16)
	var button := _solid(inset, at, BARE)
	button.blob(Vector3.UP * 0.05, Vector3(1.0, 0.38, 1.0) * radius * 0.56, 12, 4)


func _visor(at: Transform3D, shape: Callable) -> void:
	_brim(_solid(BLACK, at), [
		[1.19, 0.02, 0.0], [1.57, -0.035, 1.0], [1.59, 0.02, 1.0],
		[1.58, 0.065, 1.0], [1.5, 0.1, 0.0],
	], shape)
	_brim(_solid(BRASS, at, BARE), [
		[1.54, -0.04, 1.0], [1.60, -0.04, 1.0], [1.62, 0.0, 1.0],
		[1.61, 0.065, 1.0], [1.555, 0.07, 1.0],
	], shape)


func _peaked_cap(colour: String, band: String) -> Transform3D:
	var at := _on_top(1.55, -0.09, 0.06, 0.0)
	_visor(at, _peak)
	var cap := _solid(colour, at)
	cap.lathe([[0.0, 0.0], [1.52, 0.0], [1.56, 0.46], [1.52, 0.55]], AROUND)
	_brim(cap, [
		[1.52, 0.45, 0.0], [1.79, 0.74, 0.62], [1.88, 0.87, 1.0], [1.87, 0.98, 1.0],
		[1.76, 1.04, 0.92], [1.43, 1.06, 0.65], [0.91, 1.03, 0.32], [0.0, 1.0, 0.0],
	], _cap_lift)
	var piping := _solid(band, at, BARE)
	piping.lathe([[1.56, 0.18], [1.575, 0.42], [1.53, 0.49]], AROUND)
	_brim(piping, [
		[1.87, 0.86, 1.0], [1.897, 0.87, 1.0], [1.896, 0.93, 1.0], [1.87, 0.945, 1.0],
	], _cap_lift)
	_braid(at)
	return at


func _peak(angle: float) -> Vector2:
	return Vector2(0.7, -0.24) * pow(maxf(cos(angle), 0.0), 1.8)


func _cap_lift(angle: float) -> Vector2:
	return Vector2(0.0, 0.22 * cos(angle))


func _braid(at: Transform3D) -> void:
	var cord := _solid(BRASS, at, FINE)
	var path := []
	for i in range(-12, 13):
		var angle := i * 0.105
		path.append(_level(angle) * 1.596 + Vector3.UP * (0.205 + 0.09 * angle * angle))
	cord.pipe(path, 0.064)
	for side: float in SIDES:
		var out := _level(side * 1.26)
		_stud(at * Transform3D(_frame(out, Vector3.UP), out * 1.61 + Vector3.UP * 0.35),
				0.126, BRASS, GILT)


func _ear_cut(angle: float) -> Vector2:
	var front := smoothstep(0.45, 1.25, absf(angle))
	var back := smoothstep(1.55, 2.64, absf(angle))
	return Vector2(0.105, -0.28) * front + Vector2(-0.04, -0.11) * back


func _shell_normal(point: Vector3) -> Vector3:
	return Vector3(point.x, maxf(0.0, point.y - 0.12) * 2.25, point.z).normalized()
