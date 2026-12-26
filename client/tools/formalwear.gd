# Fitted jackets, neckwear and outerwear cut around a countryball.
extends "res://tools/tailoring.gd"

const CHARCOAL := "#30394c"
const NOTCH := "#47526b"
const MIDNIGHT := "#181827"
const SATIN := "#38354d"
const TWEED := "#814433"
const WELT := "#c07b46"
const WINE := "#8d1533"
const SCARF := "#c61c36"
const ERMINE := "#fff8de"
const OILSKIN := "#ffbd16"
const STORM := "#253450"
const NECK := 0.335
const KNOT := 0.398


func _pocket_square() -> void:
	for i in 3:
		var x := -0.715 + i * 0.082
		var top := 0.081 + 0.05 * absf(i - 1.0)
		_panel(LINEN, [[top, x - 0.033, x - 0.027], [0.31, x - 0.07, x + 0.091]],
				0.17 + i * 0.016)
	_tab(BLACK, -0.634, 0.345, 0.26, 0.361, 0.232)
	_tab(CHARCOAL, -0.634, 0.35, 0.298, 0.401, 0.248)


func _business_suit() -> void:
	_jacket(CHARCOAL)
	var lapel := [
		[-0.019, 0.292, 0.491], [0.124, 0.255, 0.426], [0.169, 0.243, 0.365],
		[0.202, 0.232, 0.464], [0.45, 0.167, 0.371], [0.731, 0.089, 0.233],
		[1.098, 0.011, 0.024],
	]
	for side: float in SIDES:
		_suit_lapel(lapel, side, NOTCH, "#687592")
	_pocket_square()
	_button(BLACK, 0.0, 1.16, FACE, 0.08)
	_button(BLACK, 0.0, 1.59, FACE, 0.078)


func _tuxedo() -> void:
	_jacket(MIDNIGHT)
	var lapel := [
		[-0.022, 0.312, 0.403], [0.094, 0.273, 0.52], [0.248, 0.241, 0.516],
		[0.424, 0.2, 0.47], [0.575, 0.161, 0.387], [0.781, 0.096, 0.233],
		[1.043, 0.009, 0.024],
	]
	for side: float in SIDES:
		_suit_lapel(lapel, side, SATIN, "#777798")
	_button(SILVER, 0.0, 1.097, FACE, 0.078)
	_button(SILVER, 0.0, 1.57, FACE, 0.073)
	_rose(_pin(-0.602, 0.251, 0.169))


func _rose(at: Transform3D) -> void:
	var leaves := _solid("#397554", at, FINE)
	leaves.blob(Vector3(0.08, 0.018, 0.062), Vector3(0.082, 0.039, 0.122),
			8, 4, Basis(Vector3.UP, 0.625))
	for i in 6:
		var turn := Basis(Vector3.UP, TAU * i / 6)
		var at_edge := turn * Vector3(0.0, 0.059, 0.102)
		_solid(WINE, at, BARE).blob(at_edge, Vector3(0.091, 0.08, 0.06), 8, 4, turn)
	_solid(RUBY, at, BARE).blob(Vector3.UP * 0.142, Vector3(0.121, 0.065, 0.111))
	_solid("#ff716d", at, BARE).blob(Vector3(0.04, 0.196, 0.03), Vector3(0.053, 0.02, 0.024))


func _waistcoat() -> void:
	_coat(TWEED)
	_shirt()
	for side: float in SIDES:
		_panel(WELT, [[-0.018, 0.314, 0.42], [0.346, 0.212, 0.32],
				[0.641, 0.126, 0.204], [0.962, 0.003, 0.046]], 0.201, side)
		_tab("#3c2330", side * 0.831, 0.364, 0.438, 0.562, 0.206)
		_tab(WELT, side * 0.831, 0.39, 0.488, 0.589, 0.228)
		_drape(LEATHER, [[0.32, 2.49, PI], [0.503, 2.49, PI]], 0.165, side)
	_tab(BRASS, PI, 0.169, 0.287, 0.536, 0.201)
	_tab(LEATHER, PI, 0.108, 0.329, 0.497, 0.212)
	_tab(WELT, 0.0, 0.047, 0.95, 1.969, 0.172)
	for drop: float in [0.951, 1.276, 1.676]:
		_button(BRASS, 0.0, drop, 0.214, 0.082)
	_watch_chain()


func _watch_chain() -> void:
	var path := []
	for i in 21:
		var t := i / 20.0
		var drop := lerpf(0.951, 0.465, t) + 0.464 * sin(PI * t)
		var at := _point(0.814 * t, drop, 0.215 + 0.047 * sin(PI * t))
		path.append(at)
		if i % 2:
			_skin_solid(PALE_GOLD).blob(at, Vector3.ONE * 0.043, 6, 3)
	_skin_solid(BRASS).pipe(path, 0.022, 5)
	_gem(_pin(0.81, 0.406, 0.222), BRASS, IVORY, 0.138)


func _necktie() -> void:
	var blade := [
		[0.098, -0.056, 0.056], [0.475, -0.081, 0.081],
		[0.93, -0.124, 0.124], [1.259, -0.006, 0.006],
	]
	_panel("#411327", blade, NECK, 1.0, 0.25)
	_drape(WINE, blade, NECK + 0.026, 1.0, 5)
	for i in 3:
		var drop := 0.327 + 0.247 * i
		var width := 0.07 + 0.02 * i
		_diagonal(drop, width, 0.067, PALE_GOLD)
		_diagonal(drop + 0.072, width, 0.029, RUBY)
	_knot("#691332", RUBY)


func _diagonal(drop: float, width: float, length: float, colour: String) -> void:
	var rows := []
	for d: float in [drop, drop + length]:
		var row := PackedVector3Array()
		for i in 5:
			var t := i / 4.0 - 0.5
			row.append(_point(width * t * 2.0, d + t * 0.163, 0.371))
		rows.append(row)
	_skin_solid(colour).grid(rows, Vector3.ZERO, Vector3.ZERO, false)


func _knot(shade: String, silk: String) -> void:
	var knot := [[-0.155, -0.12, 0.12], [-0.037, -0.114, 0.114], [0.212, -0.06, 0.06]]
	_panel(shade, knot, KNOT, 1.0, 0.35)
	_drape(silk, knot, KNOT + 0.027, 1.0, 6)
	_drape(shade, [[-0.156, -0.116, -0.05], [0.131, -0.072, -0.059]],
			KNOT + 0.032, 1.0, 3)
	_drape(shade, [[-0.152, -0.038, 0.122], [-0.098, 0.012, 0.112],
			[0.093, 0.068, 0.083]], KNOT + 0.031, 1.0, 4)


func _cravat() -> void:
	var cut := [
		[0.0, -0.085, 0.085], [0.439, -0.193, 0.193], [0.782, -0.173, 0.173],
		[1.056, -0.113, 0.113], [1.286, -0.005, 0.005],
	]
	_panel("#1f2148", cut, NECK, 1.0, 0.282)
	_drape("#38489e", cut, NECK + 0.025, 1.0, 8)
	for side: float in SIDES:
		_panel("#7380cd", [[0.12, 0.03, 0.049], [0.439, 0.108, 0.14],
				[0.782, 0.112, 0.13], [1.122, 0.056, 0.062]], 0.376, side)
	_knot("#252559", "#5361b5")
	_gem(_pin(0.0, 0.49, KNOT), PALE_GOLD, "#a6dfea", 0.117)


func _bandana() -> void:
	_strip(SCARF, [[-0.034, SUNK], [0.0, NECK], [0.123, 0.394],
			[0.302, 0.385], [0.372, NECK], [0.415, SUNK]], FINE)
	_trim(LINEN, 0.144, 0.205, 0.407)
	var bib := [
		[0.141, -0.81, 0.81], [0.4, -0.665, 0.665], [0.646, -0.518, 0.518],
		[0.85, -0.381, 0.381], [1.088, -0.212, 0.212], [1.391, -0.006, 0.006],
	]
	_drape(SCARF, bib, 0.431, 1.0, 24)
	for side: float in SIDES:
		var edge := []
		for row: Array in bib:
			edge.append([row[0], maxf(0.0, row[2] - 0.07), row[2]])
		_drape(WINE, edge, 0.442, side, 3)
		_drape(LINEN, [[0.301, 0.534, 0.588], [0.625, 0.324, 0.376],
				[0.908, 0.148, 0.2], [1.159, 0.0, 0.036]], 0.448, side, 3)
		_bandana_tails(side)
	_skin_solid(WINE, FINE).blob(_point(PI, 0.185, 0.38), Vector3(0.249, 0.191, 0.238))
	for i in range(-2, 3):
		var drop := 0.691 - absf(i) * 0.125
		_diamond(0.166 * i, drop)


func _diamond(angle: float, drop: float) -> void:
	var mark := _pin(angle, drop, 0.454)
	var turn := Basis(Vector3.UP, PI * 0.25)
	_solid(LINEN, mark, BARE).box(Vector3.ZERO, Vector3(0.105, 0.016, 0.105), turn)
	_solid(SCARF, mark, BARE).box(Vector3.UP * 0.015, Vector3(0.056, 0.016, 0.056), turn)


func _bandana_tails(side: float) -> void:
	var offset := 0.186 * side
	var tip := 0.79 + offset
	_panel(SCARF, [[0.22, PI, PI + 0.064], [0.377, PI + 0.017, PI + 0.155],
			[tip, PI + 0.28, PI + 0.311]], 0.443, side, 0.107)
	_panel(LINEN, [[0.31, PI + 0.039, PI + 0.057], [0.43, PI + 0.093, PI + 0.123],
			[tip - 0.087, PI + 0.233, PI + 0.252]], 0.478, side)


func _royal_cape() -> void:
	var cape := [
		[0.006, 0.409, SUNK], [0.089, 0.41, 0.417], [0.312, 0.434, 0.421],
		[0.566, 0.466, 0.424], [0.861, 0.613, 0.433], [1.064, 0.678, 0.426],
		[1.372, 0.773, 0.432], [1.732, 0.864, 0.427], [2.115, 0.926, 0.256],
		[2.317, 0.931, SUNK],
	]
	_outer("#ce0d32", cape, 0.12)
	_binding(PALE_GOLD, cape.slice(1, 8), 0.006, 0.069, 0.454)
	var collar := [
		[-0.194, 0.379, SUNK], [-0.093, 0.349, 0.492], [0.053, 0.353, 0.579],
		[0.226, 0.401, 0.571], [0.371, 0.494, 0.548], [0.421, 0.584, 0.394],
	]
	_outer(ERMINE, collar)
	for i in 22:
		_ermine_spot(lerpf(0.635, TAU - 0.635, i / 21.0))
	for side: float in SIDES:
		_gem(_pin(0.466 * side, 0.114, 0.605), PALE_GOLD, RUBY, 0.152)
	_chain_clasp(0.466, 0.114, 0.416, 0.627)


func _chain_clasp(edge: float, from: float, sag: float, lift: float) -> void:
	var chain := []
	for i in 15:
		var t := i / 14.0
		chain.append(_point(lerpf(-edge, edge, t), from + sag * sin(PI * t), lift))
	_skin_solid(GILT).pipe(chain, 0.034, 6)


func _ermine_spot(angle: float) -> void:
	var spot := _pin(angle, 0.199, 0.572)
	var fur := _solid("#2f2430", spot, BARE)
	fur.blob(Vector3.ZERO, Vector3(0.053, 0.038, 0.093), 7, 4)
	for side: float in SIDES:
		fur.blob(Vector3(0.034 * side, 0.0, -0.051), Vector3(0.039, 0.034, 0.048), 6, 3)


func _raincoat() -> void:
	_coat(OILSKIN)
	_strip(OCHRE, [[-0.1, SUNK], [-0.127, 0.236], [0.239, 0.255], [0.275, CLOTH]])
	_strip("#ffdf49", [[-0.097, SUNK], [-0.092, FACE], [0.014, 0.287],
			[0.185, 0.273], [0.229, FACE]], FINE)
	_tab(OCHRE, 0.0, 0.196, -0.003, 1.725, 0.268)
	_tab(OILSKIN, 0.011, 0.193, -0.003, 1.702, 0.293)
	for drop: float in [0.221, 0.538, 0.893, 1.317]:
		_button(STORM, 0.009, drop, 0.301, 0.086)
	for side: float in SIDES:
		_pouch(side * 0.853, 0.318, 0.359, 0.988, "#ea8d0c", "#ffda43", STORM)
		_cord(side)
	_drape(OCHRE, [[0.078, 2.017, 4.266], [0.442, 2.277, 4.006],
			[0.72, 2.72, 3.563], [0.823, 3.066, 3.217]], 0.233, 1.0, 24)
	_drape("#ffdc31", [[0.125, 2.037, 4.246], [0.4, 2.308, 3.975],
			[0.679, 2.737, 3.546], [0.758, 3.081, 3.202]], 0.312, 1.0, 24)


func _cord(side: float) -> void:
	var loop := []
	var length := 0.56 + 0.094 * side
	for i in 6:
		var t := i / 5.0
		var angle := (0.339 - 0.094 * sin(2.0 * t)) * side
		loop.append(_point(angle, 0.067 + length * t, 0.311 - 0.077 * t))
	_skin_solid(STORM).tube(loop, [0.058, 0.031, 0.032, 0.03, 0.027, 0.051], 7)
	_skin_solid(LINEN).blob(loop[-1], Vector3(0.046, 0.058, 0.049), 7, 4)
