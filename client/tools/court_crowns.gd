# Lacquered court headdresses with suspended jewels and gold wire ornaments.
extends "res://tools/wearable.gd"

const SILK := "#242336"
const LACQUER := "#161625"
const GILT := "#f6bc37"
const SHINE := "#ffdf75"
const BRONZE := "#b46522"
const VERMILION := "#c12337"
const JADE := "#27977d"
const PEARL := "#fff1cf"
const BEADS := [PEARL, JADE, VERMILION, SILK, PEARL, JADE, SILK, GILT, PEARL]
const ROUND := 36
const FRINGE := 12
const EAVES := 1.9
const SUN_RAYS := 32


func _beaded_crown() -> void:
	var hat := _on_top(1.21, -0.1, -0.015, 0.0)
	_cap(hat, SILK)
	_tablet(_solid(LACQUER, hat), 1.53, 0.13, 1.72, 2.16, 0.18)
	_tablet(_solid(VERMILION, hat, BARE), 1.54, 0.054, 1.75, 2.19, 0.18)
	_belt(hat, 10, VERMILION)
	for side: float in SIDES:
		_pin(hat, side)
		for i in FRINGE:
			var x := lerpf(-1.62, 1.62, float(i) / (FRINGE - 1))
			var at := Vector3(x, 1.53 + 0.18 * pow(x / 1.75, 2.0), side * 2.12)
			_strand(hat, at, i, BEADS, 1.86 + 0.22 * absf(x))


func _cap(hat: Transform3D, cloth: String) -> void:
	_solid(cloth, hat).lathe([
		[0.0, 0.0], [1.24, 0.0], [1.28, 0.07], [1.26, 0.33], [1.34, 1.44],
		[1.37, 1.55], [0.0, 1.56],
	], ROUND)
	_solid(GILT, hat, BARE).lathe([
		[1.22, 0.01], [1.315, 0.034], [1.31, 0.115], [1.26, 0.13],
	], ROUND)
	_solid(GILT, hat, BARE).lathe([[1.255, 0.4], [1.31, 0.42], [1.32, 0.48],
			[1.255, 0.5]], ROUND)


func _belt(hat: Transform3D, count: int, stone: String) -> void:
	for i in count:
		var angle := TAU * i / count
		var frame := hat * Transform3D(Basis(Vector3.UP, -angle), _level(angle) * 1.29)
		var bezel := _solid(GILT, frame, BARE)
		bezel.box(Vector3(0.36, 0.26, 0.03), Vector3(0.05, 0.32, 0.08))
		var turn := Basis(Vector3.BACK, PI / 4)
		bezel.box(Vector3.UP * 0.26, Vector3(0.219, 0.219, 0.07), turn)
		_solid(stone, frame, BARE).box(Vector3(0.0, 0.26, -0.06), Vector3(0.12, 0.12, 0.07), turn)


# A board about (0, y, 0) with half sizes x and z, its two ends in x lifted by rise.
func _tablet(solid: Solid, y: float, thick: float, x: float, z: float, rise: float) -> void:
	var half := thick * 0.5
	var rows := []
	for i in 13:
		var t := i / 6.0 - 1.0
		var p := Vector3(x * t, y, 0.0)
		rows.append(PackedVector3Array([
			p + Vector3(0, -half, -z), p + Vector3(0, half, -z),
			p + Vector3(0, half, z), p + Vector3(0, -half, z),
		]))
	var base := solid.points.size()
	solid.grid(rows, Vector3(-x, y, 0.0), Vector3(x, y, 0.0), true)
	solid.quad(base, base + 1, base + 2, base + 3, Vector3.LEFT)
	var end := solid.points.size() - 4
	solid.quad(end, end + 1, end + 2, end + 3, Vector3.RIGHT)
	# Bend after winding the faces, keeping the entire underside facing down.
	for i in range(base, solid.points.size()):
		var t := solid.points[i].x / x
		solid.points[i].y += rise * t * t


func _pin(hat: Transform3D, side: float) -> void:
	var gold := _solid(GILT, hat, FINE)
	var point := Vector3(1.59 * side, 1.035, 0.0)
	gold.tube([Vector3(1.2 * side, 1.035, 0.0), point], [0.072, 0.08])
	var cut := Basis(Vector3.RIGHT, PI / 4)
	_solid(PEARL, hat, FINE).box(point, Vector3(0.12, 0.29, 0.29), cut)
	var cord := _solid(VERMILION, hat, FINE)
	var tail := Vector3(1.84 * side, -0.52, 0.35)
	cord.tube([point, point + Vector3(side * 0.12, -0.5, 0.07), tail], [0.054, 0.048, 0.055])
	_solid(JADE, hat, BARE).blob(tail, Vector3(0.118, 0.17, 0.118), 8, 4)


func _strand(hat: Transform3D, start: Vector3, index: int, colours: Array, drop: float) -> void:
	var axis := Vector3(0.03 * start.x, -drop, start.z * 0.026)
	var thread := _solid(BRONZE, hat, BARE)
	thread.pipe([start, start + axis], 0.016, 4)
	for i in colours.size():
		var centre := start + axis * ((i + 1.0) / colours.size())
		var colour: String = colours[i] if index % 2 else colours[-1 - i]
		var stone := _solid(colour, hat, BARE)
		var size := 0.094 if i == colours.size() - 1 else 0.078
		_gem(stone, centre, size)


func _gem(solid: Solid, centre: Vector3, r: float) -> void:
	var top := solid.at(centre + Vector3.UP * r * 1.26, Vector3.UP)
	var bottom := solid.at(centre + Vector3.DOWN * r * 1.26, Vector3.DOWN)
	for i in 5:
		var out := _level(TAU * i / 5)
		solid.at(centre + out * r, out)
	for i in 5:
		var out := _level(TAU * (i + 0.5) / 5)
		var a := bottom + 1 + i
		var b := bottom + 1 + (i + 1) % 5
		solid.tri(a, b, top, out)
		solid.tri(a, b, bottom, out)


func _sun_crown() -> void:
	var hat := _on_top(1.23, -0.095, 0.015, 0.0)
	_cap(hat, LACQUER)
	_belt(hat, 12, JADE)
	_scrolls(hat)
	_tablet(_solid(SILK, hat), 1.62, 0.34, EAVES, EAVES, 0.0)
	var rim := _solid(GILT, hat, BARE)
	for height: float in [1.44, 1.81]:
		_tablet(rim, height, 0.08, EAVES + 0.04, EAVES + 0.04, 0.0)
	for i in 4:
		_eave(hat * Transform3D(Basis(Vector3.UP, PI * i * 0.5), Vector3.ZERO))
	_finial(hat)
	_sun(hat.translated_local(Vector3(0.0, 3.56, -1.85)))


func _scrolls(hat: Transform3D) -> void:
	var wire := _solid(GILT, hat, BARE)
	for i in 12:
		var angle := TAU * i / 12
		var centre := _level(angle) * 1.33 + Vector3.UP * 0.946
		_gem(_solid(SHINE, hat, BARE), centre, 0.143)
		for side: float in SIDES:
			_scroll(wire, angle, side)


func _scroll(wire: Solid, angle: float, side: float) -> void:
	var arc := []
	for j in 8:
		var turn := angle + side * 0.258 * j / 7
		var y := 0.92 + 0.332 * side * sin(TAU * j / 14)
		arc.append(_level(turn) * 1.345 + Vector3.UP * y)
	wire.tube(arc, [0.052, 0.037, 0.032, 0.036, 0.041, 0.05, 0.05, 0.024], 5)


func _eave(at: Transform3D) -> void:
	var gold := _solid(GILT, at, BARE)
	var corner := Vector3(EAVES, 1.83, -EAVES)
	gold.tube([Vector3.UP * 1.84, corner], [0.039, 0.033], 5)
	gold.box(Vector3(EAVES, 1.63, -EAVES), Vector3(0.11, 0.4, 0.11))
	for i in 8:
		var x := (i - 3.5) * 0.465
		var stud := Vector3(x, 1.62, -EAVES - 0.01)
		_gem(gold, stud, 0.097)
		var stem := Vector3(x, 1.87, -EAVES)
		var bud := stem + Vector3(0.054 * x, 0.23, -0.05)
		gold.tube([stem, bud], [0.035, 0.024], 4)
		_gem(_solid(SHINE, at, BARE), bud, 0.065)
		var cord := [SHINE, GILT, BRONZE, SHINE, GILT, PEARL]
		var length := 1.2 + 0.24 * absf(x) + 0.13 * (i % 2)
		_strand(at, Vector3(x, 1.43, -EAVES), i, cord, length)


func _finial(hat: Transform3D) -> void:
	var gold := _solid(GILT, hat, FINE)
	gold.lathe([
		[0.34, 1.84], [0.29, 1.93], [0.14, 1.97], [0.105, 2.08], [0.18, 2.22],
		[0.155, 2.33], [0.095, 2.35], [0.0, 2.43],
	], 16)
	_solid(JADE, hat, BARE).blob(Vector3.UP * 2.42, Vector3.ONE * 0.145)
	var stem := Vector3(0.0, 1.82, -1.85)
	gold.tube([stem, stem + Vector3.UP * 1.74], [0.052, 0.036], 6)


func _sun(at: Transform3D) -> void:
	var gold := _solid(GILT, at, FINE)
	var glint := _solid(SHINE, at, BARE)
	for i in SUN_RAYS:
		var a := TAU * i / SUN_RAYS
		var ray := Vector3(sin(a), cos(a), 0.0)
		var length := 1.04 if i % 2 else (1.63 if i % 4 == 0 else 1.37)
		var wire := glint if i % 2 else gold
		var r := 0.024 if i % 2 else 0.046
		wire.tube([ray * 0.3, ray * (length - 0.15), ray * length], [r, r, 0.006], 5)
	var turn := at * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO)
	_solid(GILT, turn, BARE).lathe([[0.89, 0.02], [0.902, 0.06], [0.85, 0.06],
			[0.85, 0.02], [0.89, 0.02]], ROUND)
	_solid(BRONZE, turn, FINE).lathe([[0.0, -0.07], [0.405, -0.06], [0.405, 0.076],
			[0.37, 0.103], [0.0, 0.103]], 24)
	_solid(GILT, turn, BARE).lathe([[0.407, 0.065], [0.37, 0.13], [0.302, 0.13],
			[0.306, 0.098]], 24)
	_solid(SHINE, turn, BARE).lathe([[0.316, 0.11], [0.0, 0.11]], 24)
	_sun_crow(at.translated_local(Vector3.FORWARD * 0.138))


func _sun_crow(at: Transform3D) -> void:
	var bird := _solid("#672126", at, BARE)
	bird.blob(Vector3.ZERO, Vector3(0.154, 0.097, 0.031), 12, 5, Basis(Vector3.BACK, 0.48))
	bird.blob(Vector3(0.109, 0.097, 0.0), Vector3(0.081, 0.085, 0.025), 8, 5)
	bird.tube([Vector3(0.135, 0.092, 0.0), Vector3(0.255, 0.064, 0.0)], [0.045, 0.003], 6)
	for i in 3:
		var x := (i - 1) * 0.093
		var foot := Vector3(x, -0.198 + absf(x) * 0.27, 0.0)
		bird.tube([Vector3(x * 0.56, -0.027, 0.0), foot, foot + Vector3.RIGHT * 0.048],
				[0.024, 0.016, 0.012], 5)
		var tip := Vector3(-0.23 + 0.063 * i, 0.104 + 0.077 * i, -0.003)
		bird.tube([Vector3.ZERO, tip], [0.069, 0.004], 6)
	bird.tube([Vector3(-0.238, -0.091, 0.0), Vector3.ZERO], [0.06, 0.032], 5)
