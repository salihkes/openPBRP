# The coat pattern and the garment parts that clothing packs share, cut round the ball.
extends "res://tools/wearable.gd"

const Service := preload("res://tools/service_colours.gd")
const AROUND := 56
const CLOTH := 0.115
const BELT := 0.19
const FACE := 0.17
const BRASS := "#f2c657"
const NICKEL := "#c9c9ba"
const LEATHER := "#653e25"
const GILT := "#ffcc53"
const PALE_GOLD := "#ffe797"
const BRONZE := "#b67527"
const IVORY := "#fff5dc"
const RUBY := "#da1635"
const SILVER := "#dce5f1"
const LINEN := "#fffaf3"
const FOLD := "#a3bad4"
const OCHRE := "#ce6d08"


# Pattern coordinates are the angle around the body and the drop from neck (0) to waist (1).
func _point(angle: float, drop: float, lift: float) -> Vector3:
	var side := absf(wrapf(angle, -PI, PI))
	var neck := 0.455 - 0.325 * smoothstep(0.62, 1.23, side)
	neck -= 0.066 * (1.0 - smoothstep(0.0, 0.32, side))
	neck += 0.1 * smoothstep(1.6, 2.35, side)
	var waist := 0.81 - 0.14 * pow(sin(2.0 * angle), 2.0)
	var slope := lerpf(neck, waist, drop)
	if drop > 1.0:
		slope = waist + (drop - 1.0) * 0.68
	return _on(_level(angle) + Vector3.DOWN * slope, lift)


func _ring(drop: float, lift: float) -> PackedVector3Array:
	var row := PackedVector3Array()
	for i in AROUND:
		row.append(_point(TAU * i / AROUND, drop, lift))
	return row


func _strip(colour: String, rows: Array, ink := BARE) -> void:
	var rings := []
	for row: Array in rows:
		rings.append(_ring(row[0], row[1]))
	_skin_solid(colour, ink).grid(rings, Vector3.ZERO, Vector3.ZERO, true)


func _coat(colour: String) -> void:
	_tailor(_skin_solid(colour, INK), 8)


# Close the cloth underneath so the flag stays covered during jumps.
func _tailor(shell: Solid, steps: int) -> void:
	var rows := [_ring(-0.045, SUNK)]
	for i in steps + 1:
		rows.append(_ring(1.8 * i / steps, CLOTH))
	rows.append(_ring(2.4, 0.1))
	rows.append(_ring(3.5, 0.09))
	rows.append(_ring(5.6, 0.08))
	var pole := PackedVector3Array()
	pole.resize(AROUND)
	pole.fill(_on(Vector3.DOWN, 0.08))
	rows.append(pole)
	shell.grid(rows, Vector3.ZERO, Vector3.ZERO, true)


# A raised strip cut to run between the two angles in each row of the pattern.
func _panel(colour: String, rows: Array, lift: float, side := 1.0, depth := 0.08) -> void:
	var solid := _skin_solid(colour)
	for row: Array in rows:
		var angle: float = side * row[1]
		var edge: float = side * row[2]
		var start := solid.at(_point(angle, row[0], lift))
		solid.at(_point(edge, row[0], lift))
		solid.at(_point(edge, row[0], lift - depth))
		solid.at(_point(angle, row[0], lift - depth))
		if start > 0:
			_join(solid, start)
	var last := solid.points.size() - 4
	_cap(solid, 0, 4)
	_cap(solid, last, last - 4)


func _join(solid: Solid, start: int) -> void:
	var p := solid.points
	for k in 4:
		var a := start + k
		var b := start + (k + 1) % 4
		var out := p[a] + p[b] - p[start + (k + 2) % 4] - p[start + (k + 3) % 4]
		solid.quad(a - 4, b - 4, b, a, out)


func _cap(solid: Solid, end: int, inside: int) -> void:
	var p := solid.points
	var out := p[end] + p[end + 1] - p[inside] - p[inside + 1]
	solid.quad(end, end + 1, end + 2, end + 3, out)


func _tab(
	colour: String, angle: float, width: float, top: float, foot: float, lift: float
) -> void:
	var left := angle - width * 0.5
	var right := angle + width * 0.5
	_panel(colour, [[top, left, right], [(top + foot) * 0.5, left, right],
			[foot, left, right]], lift)


func _button(colour: String, angle: float, drop: float, lift: float, size := 0.067) -> void:
	var at := _point(angle, drop, lift)
	var shape := Vector3(size, size * 0.52, size)
	_skin_solid(colour, FINE).blob(at, shape, 8, 4, _frame(at, Vector3.UP))


func _belt(leather: String, metal: String) -> void:
	_strip(leather, [[0.78, CLOTH], [0.81, BELT], [0.99, BELT], [1.08, BELT],
			[1.11, CLOTH]], FINE)
	_tab(metal, 0.0, 0.26, 0.733, 1.11, 0.24)
	_tab(leather, 0.0, 0.18, 0.799, 1.014, 0.259)
	_tab(metal, 0.063, 0.125, 0.854, 0.936, 0.28)
	for side: float in SIDES:
		for angle: float in [0.2, 1.1, 1.98, 2.7]:
			_tab(leather, side * angle, 0.079, 0.75, 1.15, 0.231)


func _placket(colour: String, metal: String) -> void:
	_tab(colour, 0.0, 0.115, 0.0, 0.8, FACE)
	for drop: float in [0.16, 0.4, 0.64]:
		_button(metal, 0.0, drop, FACE, 0.065)


func _lapels(colour: String, piping: String) -> void:
	for side: float in SIDES:
		_panel(piping, [[0.0, 0.036, 0.39], [0.2, 0.10, 0.32],
				[0.49, 0.19, 0.203]], 0.201, side)
		_panel(colour, [[0.0, 0.058, 0.36], [0.2, 0.119, 0.292],
				[0.428, 0.19, 0.2]], 0.226, side)


func _epaulette(band: String, edge: String, angle: float, metal: String) -> void:
	_tab(edge, angle, 0.26, -0.043, 0.227, 0.177)
	_tab(band, angle, 0.22, -0.017, 0.181, 0.213)
	_button(metal, angle, 0.083, 0.219, 0.074)


func _pouch(
	angle: float, width: float, top: float, foot: float, bag: String, flap: String, stud: String
) -> void:
	var left := angle - width * 0.5
	var right := angle + width * 0.5
	var fold := lerpf(top, foot, 0.34)
	var tip := lerpf(top, foot, 0.53)
	_panel(bag, [[top, left, right], [tip, left, right],
			[foot, left + 0.015, right - 0.015]], 0.263, 1.0, 0.17)
	_panel(flap, [[top, left, right], [fold, left, right],
			[tip, angle - 0.025, angle + 0.025]], 0.302)
	_button(stud, angle, fold, 0.305, 0.045)


# Embroidery on the outer cloth between two edges that can move with each row.
func _drape(colour: String, cuts: Array, lift: float, side := 1.0, steps := 10) -> void:
	var rows := []
	for cut: Array in cuts:
		var row := PackedVector3Array()
		for i in steps + 1:
			var angle := lerpf(cut[1], cut[2], float(i) / steps)
			row.append(_point(angle * side, cut[0], lift))
		rows.append(row)
	_skin_solid(colour).grid(rows, Vector3.ZERO, Vector3.ZERO, false)


func _trim(colour: String, start: float, end: float, lift := FACE) -> void:
	_strip(colour, [[start, lift], [end, lift]])


func _pin(angle: float, drop: float, lift: float) -> Transform3D:
	var place := _point(angle, drop, lift)
	return Transform3D(_frame(place, Vector3.UP), place)


func _gem(at: Transform3D, rim: String, stone: String, radius: float) -> void:
	var edge := _solid(rim, at, FINE)
	edge.blob(Vector3.ZERO, Vector3(1.0, 0.36, 1.0) * radius, 12, 4)
	var jewel := _solid(stone, at, BARE)
	jewel.blob(Vector3.UP * radius * 0.31, Vector3(0.69, 0.42, 0.69) * radius, 10, 4)
	var light := _solid("#fffbea", at, BARE)
	light.blob(Vector3(0.21, 0.66, 0.22) * radius, Vector3(0.18, 0.08, 0.16) * radius, 6, 3)


func _shirt() -> void:
	_drape("#e4ebf2", [
		[0.0, -0.345, 0.345], [0.26, -0.24, 0.24], [0.525, -0.157, 0.157],
		[0.826, -0.068, 0.068], [1.032, -0.003, 0.003],
	], 0.154)
	for side: float in SIDES:
		_panel(FOLD, [[0.0, 0.006, 0.304], [0.134, 0.062, 0.273],
				[0.416, 0.153, 0.165]], 0.214, side)
		_drape(LINEN, [[-0.012, 0.012, 0.31], [0.11, 0.061, 0.277],
				[0.361, 0.148, 0.158]], 0.243, side, 4)
	_tab(LINEN, 0.0, 0.083, 0.08, 0.81, FACE)
	for drop: float in [0.215, 0.55]:
		_button(SILVER, 0.0, drop, 0.197, 0.055)


func _jacket(cut: String) -> void:
	_coat(cut)
	_shirt()
	_tab(BLACK, 0.0, 0.029, 1.031, 1.9, 0.14)
	_tab(BLACK, PI, 0.02, 0.965, 1.995, 0.148)
	for side: float in SIDES:
		_tab(BLACK, 0.902 * side, 0.389, 0.539, 0.76, 0.164)
		_tab(cut, 0.902 * side, 0.373, 0.531, 0.71, 0.204)


func _suit_lapel(cuts: Array, side: float, cloth: String, sheen: String) -> void:
	var edge := []
	for cut: Array in cuts:
		edge.append([cut[0], cut[1], cut[1] + 0.022])
	_panel(BLACK, cuts, 0.19, side)
	_drape(cloth, cuts, 0.213, side, 6)
	_drape(sheen, edge, 0.233, side, 2)


# A split overcoat with its neck, front edges and hem turned under the garment.
func _outer(cloth: String, cuts: Array, pleat := 0.0, ink := FINE) -> void:
	var rows := []
	for cut: Array in cuts:
		var row := PackedVector3Array()
		row.append(_point(cut[1] - 0.033, cut[0], SUNK))
		for i in 85:
			var a := lerpf(cut[1], TAU - cut[1], i / 84.0)
			var back := smoothstep(0.89, 1.81, minf(a, TAU - a))
			var flare: float = cut[2] + back * pleat * (0.5 - 0.5 * cos(16 * a))
			row.append(_point(a, cut[0], flare))
		row.append(_point(0.033 - cut[1], cut[0], SUNK))
		rows.append(row)
	_skin_solid(cloth, ink).grid(rows, Vector3.ZERO, Vector3.ZERO, false)


func _binding(colour: String, cuts: Array, start: float, width: float, lift: float) -> void:
	var edge := []
	for cut: Array in cuts:
		edge.append([cut[0], cut[1] + start, cut[1] + start + width])
	for side: float in SIDES:
		_drape(colour, edge, lift, side, 4)
