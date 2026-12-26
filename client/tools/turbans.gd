# Court turbans with wrapped linen, a scarlet cap and a jewelled aigrette.
extends "res://tools/wearable.gd"

const IVORY := "#efe3c9"
const LINEN := "#e5e5df"
const PEARL := "#fff9ed"
const BRASS := "#a46b23"
const GILT := "#f7be49"
const SCARLET := "#bd1f32"
const CLOTH := [[0.0, 0.0], [0.27, 0.084], [0.65, 0.129], [0.87, 0.106], [0.95, 0.059]]
const CREASE := [[0.95, 0.059], [1.0, 0.0]]
const ROUND := 32
const QUILLS := ["#c88222", "#efb330", "#ffd676", "#e69a20", "#ffe393", "#ebac3f", "#cc8b22"]


func _grand_turban() -> void:
	var hat := _on_top(1.59, 0.04, 0.025, 0.0, -0.08)
	var bulb := [
		[1.12, 0.0], [1.63, 0.07], [2.0, 0.27], [2.3, 0.62],
		[2.47, 1.1], [2.54, 1.63], [2.52, 2.14], [2.41, 2.62],
		[2.2, 3.06], [1.86, 3.45], [1.43, 3.77], [0.96, 3.98],
		[0.56, 4.05], [0.34, 4.02],
	]
	_wrap(hat, bulb, IVORY, 14, 1.88)
	_sash(hat)
	_solid(SCARLET, hat).lathe([
		[0.55, 3.87], [0.44, 4.09], [0.35, 4.34], [0.31, 4.39], [0.0, 4.41],
	], 20)


func _sash(hat: Transform3D) -> void:
	var hem := _solid("#e8d9bb", hat, FINE)
	hem.lathe([
		[0.0, 0.0], [1.46, -0.04], [1.79, 0.03], [2.04, 0.18],
		[2.29, 0.38], [2.43, 0.62], [2.45, 0.73], [2.4, 0.79], [2.28, 0.8],
	], 40)
	for i in hem.points.size():
		var p := hem.points[i]
		var rise := 0.11 * p.x * smoothstep(0.08, 0.75, p.y)
		var out := Vector3(p.x, 0.0, p.z).normalized()
		hem.points[i] += (Vector3.UP + out * 0.59) * rise


func _plume_turban() -> void:
	var hat := _on_top(1.56, 0.025, 0.03, 0.0, 0.06)
	var roll := [
		[1.24, 0.0], [1.71, 0.07], [1.95, 0.23], [2.06, 0.55], [2.08, 0.91],
		[2.0, 1.27], [1.81, 1.52], [1.49, 1.66], [1.16, 1.59],
	]
	_wrap(hat, roll, LINEN, 16, -0.97)
	_solid("#bac2d1", hat).lathe([[0.0, 0.0], [1.51, 0.0], [1.74, 0.16]], ROUND)
	_fur(hat)
	var clip := hat * Transform3D(Basis(Vector3.BACK, -0.18), Vector3(0.06, 0.73, -2.18))
	_plume(clip)
	_fan(clip)
	_brooch(clip)


# Each strip runs diagonally from the foot to the inner lip, closing on its neighbour.
func _wrap(hat: Transform3D, profile: Array, fabric: String, folds: int, turn: float) -> void:
	var silk := _solid(fabric, hat)
	var shade := _solid("#b2a58e" if fabric == IVORY else "#99a3b4", hat)
	for i in folds:
		var start := TAU * i / folds
		var stop := TAU * (i + 1) / folds
		start += 0.035 * sin(start * 5.0)
		stop += 0.035 * sin(stop * 5.0)
		var span := Vector2(start, stop - start)
		_pleat(silk, profile, span, turn, CLOTH)
		_pleat(shade, profile, span, turn, CREASE)


func _pleat(solid: Solid, profile: Array, span: Vector2, turn: float, hem: Array) -> void:
	var base := solid.points.size()
	for j in profile.size():
		var t := float(j) / (profile.size() - 1)
		var row: Array = profile[j]
		var puff := 0.18 + 0.82 * sin(PI * t)
		for offset: Array in hem:
			var angle: float = span.x + span.y * offset[0]
			var twist := t * turn + 0.14 * sin(PI * t) * sin(angle * 2.0 + t)
			var radius: float = row[0] + puff * offset[1]
			var point: Vector3 = _level(angle + twist) * radius + Vector3.UP * row[1]
			solid.at(point)
	for j in profile.size() - 1:
		for k in hem.size() - 1:
			var a := base + j * hem.size() + k
			var b := a + hem.size()
			solid.indices.append_array([a, a + 1, b, a + 1, b + 1, b])


func _fur(hat: Transform3D) -> void:
	var neck := hat * Transform3D(Basis(Vector3.BACK, -0.12), Vector3(0.0, 1.34, 0.0))
	var sable := _solid("#25222b", neck)
	sable.lathe([
		[1.32, 0.0], [1.56, 0.36], [1.64, 0.93], [1.62, 1.13],
		[1.54, 1.25], [1.32, 1.32], [0.86, 1.37], [0.0, 1.4],
	], 64)
	for i in sable.points.size():
		var p := sable.points[i]
		var a := atan2(p.x, p.z) + 0.07 * p.y
		var tuft := 0.017 * sin(23.0 * a) + 0.015 * cos(9.0 * a)
		sable.points[i] += Vector3(p.x, 0.0, p.z) * tuft


func _plume(clip: Transform3D) -> void:
	for i in QUILLS.size():
		var s := (i - 3.0) / 3.0
		var end := 4.08 - 0.39 * s * s + 0.035 * cos(i * 2.8)
		var path := [
			Vector3(0.04 * s, 0.45, 0.0), Vector3(0.2 * s, 1.32, 0.22),
			Vector3(0.33 * s, 2.11, 0.41), Vector3(0.46 * s, 2.85, 0.69),
			Vector3(0.55 * s + 0.04, 3.34 - 0.2 * s * s, 1.0),
			Vector3(0.62 * s + 0.13, end - 0.32, 1.29),
			Vector3(0.66 * s + 0.23, end - 0.1, 1.53),
			Vector3(0.71 * s + 0.34, end, 1.75),
			Vector3(0.76 * s + 0.43, end - 0.035, 1.94),
		]
		var straw := _solid(QUILLS[i], clip, FINE)
		var radii := [0.07, 0.13, 0.138, 0.14, 0.132, 0.114, 0.083, 0.052, 0.012]
		straw.tube(path, radii, 7, 0.76)


func _fan(clip: Transform3D) -> void:
	var gold := _solid(GILT, clip, FINE)
	var pearls := _solid(PEARL, clip, BARE)
	for i in range(-3, 4):
		var length := 1.34 - 0.065 * absf(i)
		var turn := Basis(Vector3.BACK, 0.25 * i)
		var tip := turn * Vector3(0.0, length, -0.075)
		var base := Vector3(0.0, 0.0, -0.075)
		gold.tube([base, base.lerp(tip, 0.83), tip], [0.04, 0.135, 0.044], 7, 0.6)
		pearls.blob(tip, Vector3.ONE * 0.117, 8, 5)
		var inlay := turn * Vector3(0.0, length - 0.32, -0.14)
		pearls.blob(inlay, Vector3(0.074, 0.23, 0.047), 8, 5, turn)


func _brooch(clip: Transform3D) -> void:
	var bezel := _solid(BRASS, clip, FINE)
	bezel.blob(Vector3.FORWARD * 0.14, Vector3(0.4, 0.5, 0.14), 16, 8)
	var pearls := _solid(PEARL, clip, BARE)
	for i in 16:
		var angle := TAU * i / 16.0
		var centre := Vector3(0.324 * sin(angle), 0.425 * cos(angle), -0.22)
		pearls.blob(centre, Vector3.ONE * 0.063, 6, 4)
	_solid(GILT, clip, BARE).blob(Vector3.FORWARD * 0.25, Vector3(0.265, 0.35, 0.094))
	_solid(SCARLET, clip, BARE).blob(Vector3.FORWARD * 0.31, Vector3(0.201, 0.29, 0.103))
	pearls.blob(Vector3(0.063, 0.1, -0.401), Vector3(0.045, 0.071, 0.023), 6, 4)
