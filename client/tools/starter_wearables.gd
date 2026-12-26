# Headwear, neckwear, glasses and medals for the starter packs.
extends "res://tools/wearable.gd"

const GOLD := "#c9a23a"


func _fez() -> void:
	var placed := _on_top(1.02, 0.14, 0.1)
	_solid("#a81c2c", placed).lathe([[1.04, 0.0], [0.80, 1.25], [0.0, 1.27]], 20)
	var tassel := _solid(BLACK, placed, FINE)
	tassel.blob(Vector3(0.0, 1.3, 0.0), Vector3(0.09, 0.06, 0.09), 6, 4)
	var cord := [
		Vector3(0.0, 1.29, 0.0), Vector3(0.4, 1.36, 0.14),
		Vector3(0.82, 1.18, 0.3), Vector3(0.95, 0.62, 0.36),
	]
	tassel.pipe(cord, 0.035, 6)
	tassel.blob(Vector3(0.95, 0.42, 0.36), Vector3(0.1, 0.26, 0.1), 6, 4)


func _ushanka() -> void:
	var placed := _on_top(1.3, 0.2, 0.07, 0.0)
	var fur := _solid("#6b6258", placed)
	fur.lathe([[1.3, 0.0], [1.36, 0.46], [1.2, 0.84], [0.7, 1.04], [0.0, 1.08]], 20)
	for side: float in SIDES:
		fur.blob(Vector3(1.4 * side, 0.56, 0.05), Vector3(0.16, 0.46, 0.66), 10, 5)
	fur.blob(Vector3(0.0, 0.52, -1.34), Vector3(0.74, 0.36, 0.15), 10, 5)
	_solid(GOLD, placed, FINE).blob(Vector3(0.0, 0.56, -1.5), Vector3(0.1, 0.1, 0.04), 6, 4)
	var tie := [
		Vector3(-1.4, 1.02, 0.05), Vector3(-0.5, 1.2, 0.05),
		Vector3(0.5, 1.2, 0.05), Vector3(1.4, 1.02, 0.05),
	]
	_solid(BLACK, placed, FINE).pipe(tie, 0.03, 5)


func _beret() -> void:
	var placed := _on_top(1.0, 0.06, 0.02, 0.0, 0.0)
	var felt := _solid("#1b1b22", placed)
	felt.lathe([[1.02, 0.0], [1.04, 0.12], [0.95, 0.16]], 20)
	var slouch := Basis(Vector3.BACK, -0.2)
	felt.blob(Vector3(0.26, 0.26, 0.04), Vector3(1.36, 0.27, 1.26), 16, 6, slouch)
	var stalk := [Vector3(0.18, 0.5, 0.04), Vector3(0.2, 0.66, 0.04)]
	_solid("#1b1b22", placed, FINE).tube(stalk, [0.035, 0.03], 5)


func _hair_bow() -> void:
	var ribbon := _solid("#c8324a", _on_top(0.4, 0.04, 0.1, -0.1, -0.16))
	for side: float in SIDES:
		var lean := Basis(Vector3.BACK, 0.35 * side)
		ribbon.blob(Vector3(0.52 * side, 0.32, 0.0), Vector3(0.5, 0.34, 0.2), 10, 5, lean)
	ribbon.blob(Vector3(0.0, 0.26, 0.0), Vector3(0.17, 0.2, 0.2), 8, 4)


# A band round the ball from rows [[slope below level, grow] ...], eased where a box has corners.
func _band(solid: Solid, rows: Array, around: int) -> void:
	var rings := []
	for row: Array in rows:
		var ring := PackedVector3Array()
		for i in around:
			var angle := TAU * i / around
			var slope: float = row[0] * (1.0 - 0.11 * pow(sin(2.0 * angle), 2.0))
			ring.append(_on(_level(angle) + Vector3.DOWN * slope, row[1]))
		rings.append(ring)
	solid.grid(rings, Vector3(0.0, -3.0, 0.0), Vector3(0.0, 3.0, 0.0), true)


func _scarf() -> void:
	var wool := _solid("#b7243b")
	_band(wool, [
		[0.69, SUNK], [0.68, 0.35], [0.65, 0.43], [0.62, 0.455], [0.51, 0.45],
		[0.462, 0.4], [0.45, 0.32], [0.43, SUNK],
	], 48)
	var stripe := _skin_solid("#f8ca78")
	_band(stripe, [[0.628, 0.463], [0.59, 0.465]], 48)
	var turn := _frame(Vector3.UP, -_level(-0.66)) * Basis(Vector3.RIGHT, -0.35)
	var knot := _on(_level(-0.66) + Vector3.DOWN * 0.5, 0.53)
	wool.blob(knot, Vector3(0.285, 0.25, 0.2), 12, 6, turn)
	var tail := Transform3D(turn, knot)
	_solid("#95132b", tail, FINE).box(Vector3.DOWN * 0.31, Vector3(0.39, 0.46, 0.14))
	for y: float in [-0.475, -0.37]:
		stripe.box(knot + turn * Vector3.UP * y, Vector3(0.4, 0.055, 0.15), turn)


func _bow_tie() -> void:
	var knot := _at(-1.15, 0.0, 0.43)
	var tie := Transform3D(Basis(Vector3.RIGHT, -0.48), knot)
	var silk := _solid("#262838", tie, FINE)
	for side: float in SIDES:
		_wing(silk, side)
		var fold := Vector3(0.29 * side, 0.0, -0.106)
		_solid("#464b66", tie, BARE).blob(fold, Vector3(0.17, 0.035, 0.025), 8, 4)
	silk.blob(Vector3(0.0, 0.0, 0.18), Vector3(0.12, 0.1, 0.28))
	_solid("#181925", tie, FINE).blob(Vector3.FORWARD * 0.065, Vector3(0.168, 0.18, 0.158))


func _wing(silk: Solid, side: float) -> void:
	var rows := []
	var profile := [[0.07, 0.02], [0.17, 0.14], [0.5, 0.27], [0.59, 0.255], [0.61, 0.0]]
	for cut: Array in profile:
		var row := PackedVector3Array()
		for i in 12:
			var a := TAU * i / 12
			var y: float = cut[1] * clampf(1.5 * cos(a), -1.0, 1.0)
			var z := 0.115 * sin(a) if cut[1] > 0.0 else 0.0
			row.append(Vector3(cut[0] * side, y, z))
		rows.append(row)
	silk.grid(rows, Vector3.ZERO, Vector3.RIGHT * side, true)


func _glasses() -> void:
	var wire := _skin_solid("#2a2a2e")
	var eyes := [_eye(-1.0), _eye(1.0)]
	for eye: Transform3D in eyes:
		var path := []
		for k in 17:
			path.append(eye * Vector3(0.8 * cos(TAU * k / 16.0), 0.0, 0.8 * sin(TAU * k / 16.0)))
		wire.pipe(path, 0.055, 5)
	for side: float in SIDES:
		var hinge: Vector3 = _eye(side) * Vector3(0.8 * side, 0.0, 0.0)
		var temple := _on(Vector3(1.9 * side, 0.0, -0.9), 0.14)
		var ear := _on(Vector3(2.1 * side, 0.05, 0.3), 0.1)
		wire.tube([hinge, temple, ear], [0.04, 0.04, 0.03], 5)
	var bridge: Vector3 = (eyes[0].origin + eyes[1].origin) * 0.5 + Vector3(0.0, 0.14, -0.14)
	wire.pipe([eyes[0] * Vector3(0.78, 0.0, 0.1), bridge, eyes[1] * Vector3(-0.78, 0.0, 0.1)],
			0.045, 5)


func _badge(angle: float, slope: float) -> Transform3D:
	var axis := _level(angle) + Vector3.DOWN * slope
	return Transform3D(_frame(axis, Vector3.UP), _on(axis, 0.265))


func _medals() -> void:
	var ribbons := ["#ce3042", "#295297", "#267257"]
	var metals := ["#ffd04c", "#dbe1e9", "#d07734"]
	for k in 3:
		var at := _badge(-0.516 - 0.119 * k, 0.49)
		var ribbon := _solid(ribbons[k], at, FINE)
		ribbon.box(Vector3.DOWN * 0.074, Vector3(0.192, 0.24, 0.212))
		var braid := _solid("#fff3c8", at, BARE)
		braid.box(Vector3.UP * 0.056, Vector3(0.039, 0.022, 0.195))
		braid.box(Vector3.FORWARD * 0.108, Vector3(0.147, 0.135, 0.038))
		var medal := _badge(-0.516 - 0.119 * k, 0.658)
		_solid(metals[k], medal, FINE).lathe([
			[0.0, -0.145], [0.106, -0.045], [0.112, 0.066], [0.098, 0.092], [0.0, 0.092],
		], 12)
		_solid("#fff1b3", medal, BARE).blob(Vector3.UP * 0.095, Vector3(0.06, 0.016, 0.06), 8, 4)


func _ribbon_bar() -> void:
	var colours := ["#224f9c", "#c53534", "#20613c", "#ffd371", "#50397b", "#3390ba"]
	for i in 6:
		var pin := _badge(-0.515 - (i % 3) * 0.117, 0.49 + 0.111 * (i / 3))
		var block := _solid(colours[i], pin, FINE)
		block.box(Vector3.DOWN * 0.087, Vector3(0.205, 0.251, 0.136))
		var bars := _solid("#fff7d9", pin, BARE)
		for side: float in SIDES:
			bars.box(Vector3(0.052 * side, 0.045, 0.0), Vector3(0.029, 0.017, 0.125))


func _order_star() -> void:
	var at := _badge(-0.667, 0.546)
	var rays := _solid("#f6e9bb", at, FINE)
	for i in 8:
		var turn := Basis(Vector3.UP, TAU * i / 8)
		var root := turn * Vector3(0.0, 0.0, 0.164)
		rays.blob(root, Vector3(0.083, 0.042, 0.181), 6, 4, turn)
	_solid("#f6c447", at, BARE).lathe([
		[0.0, -0.238], [0.17, -0.12], [0.185, 0.062], [0.16, 0.082], [0.0, 0.082],
	], 16)
	_solid("#bc1734", at, BARE).blob(Vector3.UP * 0.09, Vector3(0.124, 0.055, 0.124))
	_solid("#fff5c3", at, BARE).blob(Vector3.UP * 0.14, Vector3(0.06, 0.027, 0.06), 8, 4)
