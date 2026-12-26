# Ceremonial crown and parade fez with embossed jewellery, tassels and plumes.
extends "res://tools/wearable.gd"

const ROUND := 32
const VELVET := "#29253a"
const SCARLET := "#be1f32"
const BRONZE := "#a95c24"
const BRASS := "#eda53e"
const GILT := "#ffdc70"
const PEARL := "#fff6d8"
const RUBY := "#db1c3f"
const EMERALD := "#06a478"
const SILVER := "#b2c4d1"
const TIERS := [
	[1.615, 0.32, 16], [1.39, 1.19, 14], [1.105, 2.0, 12], [0.815, 2.76, 10],
]


# A raised, faceted sunburst facing the front of its own frame.
func _burst(
	at: Transform3D, arms: int, radius: float, valley: float, depth: float, colours: Array
) -> void:
	var light := _solid(colours[0], at, BARE)
	var dark := _solid(colours[1], at, BARE)
	var centre := Vector3.FORWARD * depth
	for i in arms:
		var angle := TAU * i / arms
		var tip := _ray(angle) * radius
		var left := _ray(angle - PI / arms) * valley
		var right := _ray(angle + PI / arms) * valley
		_facet(light, centre, tip, left)
		_facet(dark, centre, tip, right)


func _ray(angle: float) -> Vector3:
	return Vector3(sin(angle), cos(angle), 0.0)


func _facet(solid: Solid, a: Vector3, b: Vector3, c: Vector3, out := Vector3.FORWARD) -> void:
	solid.tri(solid.at(a), solid.at(b), solid.at(c), out)


func _jewel(at: Transform3D, colour: String, size: float) -> void:
	var mount := at * Transform3D(Basis(Vector3.RIGHT, -PI / 2.0) * size, Vector3.ZERO)
	_solid(GILT, mount, BARE).lathe([
		[1.0, -0.23], [1.0, 0.18], [0.82, 0.39], [0.6, 0.4],
	], 8)
	_solid(colour, mount, BARE).lathe([[0.79, 0.33], [0.52, 0.72], [0.0, 0.81]], 8)
	_facet(_solid(PEARL, mount, BARE), Vector3(-0.58, 0.66, -0.07),
			Vector3(-0.12, 0.82, -0.04), Vector3(-0.23, 0.72, -0.49), Vector3.UP)


func _tiered_crown() -> void:
	var at := _on_top(1.56, -0.02, 0.038, 0.0, -0.08)
	_solid(VELVET, at).lathe([
		[0.0, -0.17], [1.53, -0.17], [1.62, 0.0], [1.53, 0.28],
		[1.31, 1.24], [1.02, 2.0], [0.72, 2.76], [0.58, 3.16], [0.39, 3.38], [0.0, 3.48],
	], ROUND)
	_brow(at)
	for i in TIERS.size():
		var tier: Array = TIERS[i]
		var place := at.translated_local(Vector3.UP * tier[1])
		_circlet(place, tier[0], tier[2], i)
	for side: float in SIDES:
		_guard(at, side)
	_panache(at.translated_local(Vector3.UP * 3.39))


func _brow(at: Transform3D) -> void:
	_solid("#761635", at).lathe([
		[0.0, -0.53], [1.3, -0.53], [1.48, -0.46], [1.55, -0.35],
		[1.54, -0.15], [1.51, -0.08],
	], ROUND)
	_solid(BRASS, at, BARE).lathe([[1.475, -0.47], [1.53, -0.42], [1.55, -0.35]], ROUND)
	var brim := _solid(BRASS, at, FINE)
	brim.lathe([
		[1.18, -0.035], [1.83, -0.15], [1.85, -0.07], [1.58, 0.1],
	], ROUND)
	for i in brim.points.size():
		var p := brim.points[i]
		p.y += 0.071 * p.x * p.x - 0.039 * p.z * p.z
		p.x *= 0.92
		brim.points[i] = p
	_solid(BRONZE, at, BARE).lathe([[1.61, -0.17], [1.66, -0.12], [1.63, 0.08]], ROUND)
	_solid(GILT, at, BARE).lathe([[1.655, -0.08], [1.67, -0.015], [1.61, 0.05]], ROUND)


func _guard(at: Transform3D, side: float) -> void:
	var turn := Basis(Vector3.UP, -side * 1.22) * Basis(Vector3.RIGHT, 0.27)
	var plate := at * Transform3D(turn, Vector3(side * 1.745, -0.1, -0.345))
	var axis := plate.rotated_local(Vector3.RIGHT, -PI * 0.5)
	_solid(BRONZE, axis, FINE).lathe([
		[0.0, -0.19], [0.41, -0.17], [0.51, -0.07], [0.51, 0.111], [0.487, 0.16],
	], 18)
	_solid(GILT, axis, BARE).lathe([[0.515, 0.1], [0.5, 0.178], [0.423, 0.192]], 18)
	_solid(VELVET, axis, BARE).lathe([[0.435, 0.178], [0.0, 0.18]], 18)
	_burst(plate.translated_local(Vector3.FORWARD * 0.189), 12, 0.425, 0.22, 0.09, [GILT, BRASS])
	_jewel(plate.translated_local(Vector3.FORWARD * 0.267), RUBY, 0.195)


func _circlet(at: Transform3D, radius: float, count: int, tier: int) -> void:
	var r := radius
	_solid(BRONZE, at, FINE).lathe([
		[r - 0.19, -0.2], [r, -0.2], [r + 0.023, -0.13], [r + 0.023, 0.13],
		[r, 0.2], [r - 0.235, 0.2],
	], ROUND)
	var rim := _solid(BRASS, at, BARE)
	rim.lathe([[r, -0.21], [r + 0.06, -0.2], [r + 0.06, -0.155], [r, -0.14]], ROUND)
	rim.lathe([[r, 0.14], [r + 0.06, 0.155], [r + 0.06, 0.206], [r - 0.03, 0.207]], ROUND)
	for i in count:
		var angle := i * TAU / count
		var centre := _level(angle) * (r + 0.046)
		var turn := Basis(Vector3.UP, -angle)
		_medallion(at * Transform3D(turn, centre), tier, i)
		_finial(at * Transform3D(turn, centre + Vector3.UP * 0.19), i)
		_festoon(at, radius + 0.08, angle, TAU / count)


func _medallion(at: Transform3D, tier: int, index: int) -> void:
	if index % 2 == 0:
		_jewel(at, RUBY if (index / 2 + tier) % 2 == 0 else EMERALD, 0.18)
		return
	_burst(at, 8, 0.192, 0.096, 0.072, [GILT, BRASS])
	_solid(PEARL, at, BARE).blob(Vector3.FORWARD * 0.086, Vector3.ONE * 0.07, 6, 3)


func _finial(at: Transform3D, index: int) -> void:
	var high := 0.4 if index % 2 == 0 else 0.315
	_solid(BRASS, at, BARE).lathe([
		[0.083, 0.0], [0.033, 0.115], [0.031, high - 0.1],
		[0.079, high - 0.089], [0.045, high - 0.04],
	], 5)
	_solid(PEARL, at, BARE).blob(Vector3.UP * high, Vector3.ONE * 0.098, 6, 3)


func _festoon(at: Transform3D, radius: float, start: float, span: float) -> void:
	var path := []
	for i in 5:
		var t := i / 4.0
		var rise := 0.275 + 0.33 * (t - 0.5) * (t - 0.5)
		path.append(_level(start + span * t) * radius + Vector3.UP * rise)
	_solid(GILT, at, BARE).tube(path, [0.025, 0.023, 0.025, 0.023, 0.025], 3)


func _panache(at: Transform3D) -> void:
	var boss := _solid(BRASS, at, FINE)
	boss.lathe([
		[0.39, -0.03], [0.4, 0.055], [0.24, 0.12], [0.14, 0.22],
		[0.27, 0.31], [0.3, 0.49], [0.19, 0.65], [0.1, 0.85], [0.0, 0.86],
	], 20)
	_solid(GILT, at, BARE).lathe([[0.295, 0.39], [0.321, 0.45], [0.291, 0.53]], 20)
	for i in 6:
		var turn := Basis(Vector3.UP, TAU * i / 6.0)
		var centre := turn * Vector3(0.0, 0.45, -0.305)
		_jewel(at * Transform3D(turn, centre), EMERALD if i % 2 else RUBY, 0.1)
	var fan := at.translated_local(Vector3.UP * 0.71)
	_ostrich(fan.rotated_local(Vector3.UP, -0.94), 0.87, SILVER)
	_ostrich(fan.rotated_local(Vector3.UP, PI + 0.48), 0.67, "#d2d6e0")
	_ostrich(fan.rotated_local(Vector3.UP, 0.035), 1.0, "#fff9ef")
	_sprig(fan.rotated_local(Vector3.BACK, 0.48))


func _ostrich(at: Transform3D, size: float, colour: String) -> void:
	var arch := Curve3D.new()
	arch.add_point(Vector3.ZERO, Vector3.ZERO, Vector3(0.23, 0.93, 0.0))
	arch.add_point(Vector3(1.21, 1.5, 0.0), Vector3(-0.6, 0.02, 0.0), Vector3(0.66, 0.0, 0.0))
	arch.add_point(Vector3(1.94, 0.93, 0.0), Vector3(0.0, 0.32, 0.0), Vector3(0.0, -0.35, 0.0))
	arch.add_point(Vector3(1.53, 0.73, 0.0), Vector3(0.18, -0.17, 0.0))
	var plume := Transform3D(at.basis * size, at.origin)
	var path := []
	var radii := []
	for i in 25:
		var t := i / 24.0
		path.append(arch.sample_baked(t * arch.get_baked_length()))
		radii.append(0.028 + 0.22 * sin(pow(t, 0.8) * PI))
	_solid(colour, plume, BARE).tube(path, radii, 8, 0.67)
	_barbs(plume, colour, path, radii)


func _barbs(at: Transform3D, colour: String, path: Array, radii: Array) -> void:
	var vanes := _solid(colour, at, BARE)
	var rib := []
	for i in range(1, path.size() - 2, 2):
		var forward: Vector3 = (path[i + 1] - path[i - 1]).normalized()
		var across := forward.cross(Vector3.BACK)
		var r: float = radii[i]
		rib.append(path[i] + Vector3.FORWARD * r * 0.665)
		for side: float in SIDES:
			var offset := across * side * r
			var root: Vector3 = path[i] + offset * 0.55
			var end: Vector3 = path[i + 1] + offset * 1.27
			vanes.tube([root, root + offset * 0.58, end], [0.092, 0.082, 0.009], 4)
	_solid("#a59ba4", at, BARE).pipe(rib, 0.016, 4)


func _sprig(at: Transform3D) -> void:
	var gilt := _solid(GILT, at, FINE)
	gilt.tube([Vector3.ZERO, Vector3(0.0, 1.62, -0.28)], [0.061, 0.028], 6)
	for i in 5:
		var point := Vector3(0.0, 0.52 + i * 0.215, -0.11 - 0.032 * i)
		var side := 1.0 if i % 2 else -1.0
		var angle := Basis(Vector3.BACK, -0.81 * side)
		gilt.blob(point + Vector3(0.15 * side, 0.14, -0.03), Vector3(0.102, 0.257, 0.071),
				7, 4, angle)
	_solid(PEARL, at, FINE).blob(Vector3(0.0, 1.65, -0.28), Vector3.ONE * 0.13, 10, 5)


func _parade_fez() -> void:
	var at := _on_top(1.32, -0.035, 0.02, 0.0, 0.05)
	_solid(SCARLET, at).lathe([
		[0.0, -0.06], [1.32, -0.06], [1.38, 0.03], [1.36, 0.23], [1.19, 1.52],
		[1.185, 1.69], [1.15, 1.76], [1.07, 1.8], [0.0, 1.815],
	], ROUND)
	_solid("#711e35", at, BARE).lathe([
		[1.36, 0.0], [1.397, 0.049], [1.393, 0.118], [1.371, 0.133],
	], ROUND)
	_solid("#e23a44", at, BARE).lathe([[1.19, 1.69], [1.164, 1.75], [1.14, 1.772]], ROUND)
	_tassel(at)
	var badge := at * Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.0, 0.965, -1.297))
	_sunburst(badge)
	_brush(badge.translated_local(Vector3.UP * 0.53))


func _sunburst(at: Transform3D) -> void:
	var bright := at.translated_local(Vector3.FORWARD * 0.042)
	_burst(at.rotated_local(Vector3.FORWARD, PI / 16.0), 16, 0.78, 0.3, 0.13, [BRASS, BRONZE])
	_burst(bright, 16, 0.86, 0.31, 0.156, [PEARL, SILVER])
	var heart := at.translated_local(Vector3.FORWARD * 0.135)
	var axis := heart.rotated_local(Vector3.RIGHT, -PI * 0.5)
	_solid(BRASS, axis, FINE).lathe([
		[0.375, -0.1], [0.375, 0.063], [0.325, 0.121], [0.0, 0.123],
	], 24)
	_solid(RUBY, axis, BARE).lathe([[0.285, 0.119], [0.267, 0.155], [0.0, 0.156]], 24)
	var pearls := _solid(PEARL, heart, BARE)
	for i in 16:
		var centre := _ray(i * TAU / 16.0) * 0.322 + Vector3.FORWARD * 0.12
		pearls.blob(centre, Vector3.ONE * 0.037, 6, 3)
	_burst(heart.translated_local(Vector3.FORWARD * 0.164), 5, 0.254, 0.108, 0.084, [PEARL, GILT])


func _brush(at: Transform3D) -> void:
	_solid(BRASS, at, FINE).lathe([
		[0.115, 0.0], [0.153, 0.41], [0.202, 0.51], [0.243, 0.53],
		[0.243, 0.64], [0.164, 0.68],
	], 16)
	_solid(GILT, at, BARE).lathe([[0.146, 0.31], [0.163, 0.395], [0.145, 0.42]], 16)
	_jewel(at.translated_local(Vector3(0.0, 0.55, -0.25)), RUBY, 0.117)
	var plume := _solid("#ebc780", at, FINE)
	plume.lathe([[0.145, 0.61], [0.27, 1.45], [0.347, 2.42], [0.322, 2.57], [0.0, 2.61]], 24)
	var fibres := [PEARL, "#ffdf96", "#ffeeb2", "#d5a54f"]
	for i in 18:
		var direction := _level(TAU * i / 18)
		var top := 2.57 + 0.094 * sin(1.64 * i)
		var path := [
			direction * 0.14 + Vector3.UP * 0.652, direction * 0.26 + Vector3.UP * 1.5,
			direction * 0.35 + Vector3.UP * 2.36, direction * 0.34 + Vector3.UP * top,
		]
		_solid(fibres[i % fibres.size()], at, BARE).tube(path, [0.035, 0.056, 0.073, 0.04], 5)


func _tassel(at: Transform3D) -> void:
	var silk := _solid(VELVET, at, FINE)
	silk.blob(Vector3(0.0, 1.848, 0.0), Vector3(0.163, 0.12, 0.163), 12, 5)
	silk.tube([
		Vector3(0.0, 1.856, 0.0), Vector3(0.67, 1.89, 0.14), Vector3(1.16, 1.829, 0.18),
		Vector3(1.33, 1.665, 0.18), Vector3(1.383, 1.39, 0.18),
	], [0.055, 0.055, 0.059, 0.062, 0.05], 8)
	var knot := at * Transform3D(Basis(Vector3.BACK, 0.164), Vector3(1.384, 1.39, 0.18))
	_solid(BRASS, knot, FINE).lathe([
		[0.102, -0.143], [0.122, -0.123], [0.115, 0.023], [0.076, 0.062], [0.0, 0.062],
	], 12)
	_solid(VELVET, knot, FINE).lathe([
		[0.0, -1.125], [0.195, -1.125], [0.18, -0.678], [0.09, -0.123],
	], 12)
	var threads := _solid("#4a4256", knot, BARE)
	for i in 8:
		var out := _level(TAU * i / 8)
		threads.tube([
			out * 0.2 + Vector3.DOWN * 1.13, out * 0.178 + Vector3.DOWN * 0.678,
			out * 0.092 + Vector3.DOWN * 0.128,
		], [0.023, 0.023, 0.01], 4)
