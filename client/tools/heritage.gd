# Felt, wool and fur caps from Anatolia, Morocco and Central Asia.
extends "res://tools/hat_trimmings.gd"

const MILK := "#fff8e7"
const SHEARLING := "#3a302d"
const FOX := "#ba642d"
const GILT := "#ffda70"
const EBONY := "#272431"


func _kalpak() -> void:
	var hat := _on_top(1.45, -0.022, 0.054, 0.0, 0.076)
	_shape(_solid("#34313a", hat), [
		[0.0, 0.0], [1.39, 0.0], [1.57, 0.08], [1.61, 0.31], [1.65, 0.63],
		[1.69, 0.98], [1.71, 1.23], [1.67, 1.37], [1.5, 1.47], [1.14, 1.47],
		[0.53, 1.37], [0.0, 1.34],
	], _crimp, SMOOTH)
	var twist := _solid("#504d55", hat, BARE)
	for i in 49:
		var angle := TAU * i / 49
		var path := []
		for j in 6:
			var y := 0.13 + 0.23 * j + 0.08 * sin(2.31 * i + j)
			var out := _level(angle + 0.03 * sin(i + j * 2.8))
			path.append(_crimp(out * (1.54 + 0.108 * y) + Vector3.UP * y))
		twist.tube(path, [0.024, 0.07, 0.062, 0.059, 0.077, 0.025], 5)


func _crimp(p: Vector3) -> Vector3:
	var angle := atan2(p.x, p.z)
	var tuft := 0.02 * sin(15.0 * angle + 3.5 * p.y) + 0.013 * cos(19.0 * angle - p.y)
	var high := smoothstep(0.0, 1.4, p.y)
	p.y += high * (0.06 * p.z - 0.06 * p.x * p.x + 0.038 * cos(angle * 7.0))
	p.z *= 0.94
	return p + Vector3(p.x, 0.0, p.z) * tuft


func _bork() -> void:
	var hat := _on_top(1.43, 0.0, 0.025)
	_shape(_solid(SHEARLING, hat), [
		[0.0, 0.0], [1.4, 0.0], [1.64, 0.08], [1.69, 0.28], [1.71, 0.57],
		[1.65, 0.78], [1.52, 0.88], [1.28, 0.88],
	], _crimp, SMOOTH)
	var profile := [
		[1.54, 0.55], [1.41, 1.01], [1.24, 1.43], [1.02, 1.77], [0.69, 2.11],
		[0.34, 2.34], [0.075, 2.43], [0.0, 2.44],
	]
	_shape(_solid("#762533", hat), profile, _tip)
	var braid := _solid(BRASS, hat, BARE)
	for i in 6:
		var path := []
		var out := _level(TAU * i / 6)
		for row: Array in profile:
			path.append(_tip(out * row[0] + Vector3.UP * row[1]))
		braid.tube(path, [0.027, 0.051, 0.051, 0.042, 0.038, 0.03, 0.022, 0.011], 6)
	_jewel(_facing_out(hat, 1.684, 0.42, 0.0), "#1f959a", Vector2(0.26, 0.3))


func _tip(p: Vector3) -> Vector3:
	p.z += 0.45 * smoothstep(0.93, 2.44, p.y)
	return p


func _janissary() -> void:
	var hat := _on_top(1.38, -0.03, 0.038, 0.0)
	_solid(MILK, hat).lathe([
		[0.0, 0.0], [1.42, 0.0], [1.39, 0.97], [1.32, 1.77], [1.26, 2.01],
		[1.16, 2.16], [0.9, 2.24], [0.54, 2.27], [0.0, 2.27],
	], ROUND)
	_lappet(hat)
	_solid("#a66526", hat, FINE).lathe([
		[1.38, 0.0], [1.45, 0.026], [1.44, 0.44], [1.38, 0.48],
	], ROUND)
	var binding := _solid(BRASS, hat, BARE)
	binding.lathe([[1.45, 0.045], [1.475, 0.056], [1.471, 0.13], [1.44, 0.14]], ROUND)
	binding.lathe([[1.44, 0.35], [1.462, 0.36], [1.462, 0.441], [1.427, 0.456]], ROUND)
	for i in 28:
		var hook := _facing_out(hat, 1.45, 0.243, TAU * i / 28)
		var diamond := Basis(Vector3.BACK, PI * 0.25)
		_solid(GILT, hook, BARE).box(Vector3.ZERO, Vector3(0.115, 0.115, 0.052), diamond)
	_spoon(_facing_out(hat, 1.44, 0.28, 0.0))


func _lappet(hat: Transform3D) -> void:
	var flap := _solid("#f2e9d6", hat, FINE)
	var cloth := [
		[1.23, 0.71, 1.67, 0.43], [1.15, 1.08, 1.93, 0.5],
		[1.04, 1.36, 1.8, 0.5], [0.97, 1.66, 1.38, 0.36],
		[0.98, 1.99, 0.48, 0.19], [1.08, 2.27, -0.42, 0.129],
		[1.11, 2.31, -0.94, 0.126], [1.01, 2.327, -1.09, 0.065],
		[0.79, 2.33, -1.14, 0.01], [0.0, 2.33, -1.14, 0.0],
	]
	for row: Array in cloth:
		for i in ROUND:
			var a := TAU * i / ROUND
			var fold := sin(sin(a) * 11.0) * lerpf(0.0, 0.07, smoothstep(1.6, 2.3, row[1]))
			var h: float = row[2] + sin(a) * sin(a) * smoothstep(2.26, 2.33, row[1]) * 0.22
			flap.at(Vector3(row[0] * sin(a), h, row[1] + row[3] * cos(a) + fold))
	for j in cloth.size() - 1:
		for i in ROUND:
			var a := j * ROUND + i
			var b := j * ROUND + (i + 1) % ROUND
			var angle := TAU * (i + 0.5) / ROUND
			var out := Vector3(sin(angle), 0.0, cos(angle))
			flap.quad(a, b, b + ROUND, a + ROUND, out)


func _spoon(at: Transform3D) -> void:
	var grip := at.rotated_local(Vector3.RIGHT, 0.068)
	var plate := _solid(BRASS, grip, FINE)
	plate.lathe([
		[0.0, -0.212], [0.25, -0.16], [0.342, 0.08], [0.26, 0.5],
		[0.184, 1.13], [0.232, 1.2], [0.215, 1.28], [0.0, 1.28],
	], 16)
	for i in plate.points.size():
		plate.points[i].z *= 0.55
	_jewel(_facing_out(grip, 0.17, 0.15, 0.0), "#981a2e", Vector2(0.16, 0.176))
	var spoon := _solid("#d2d5df", grip, FINE)
	spoon.tube([Vector3.UP * 1.18, Vector3.UP * 2.25], [0.076, 0.052])
	spoon.blob(Vector3.UP * 2.24, Vector3(0.243, 0.395, 0.079), 14, 8)
	var hollow := Vector3(0.0, 2.24, -0.052)
	_solid("#888fa7", grip, BARE).blob(hollow, Vector3(0.18, 0.333, 0.039), 12, 6)


func _tarboosh() -> void:
	var hat := _on_top(1.22, -0.017, 0.087, 0.0, 0.05)
	_solid("#a01634", hat).lathe([
		[0.0, 0.0], [1.185, 0.0], [1.252, 0.034], [1.264, 0.143], [1.218, 1.259],
		[1.208, 1.365], [1.18, 1.427], [1.1, 1.45], [0.0, 1.455],
	], SMOOTH)
	_solid("#7d0928", hat, BARE).lathe([[1.26, 0.048], [1.27, 0.12]], SMOOTH)
	_solid("#d53342", hat, BARE).lathe([[1.2, 1.4], [1.18, 1.437], [1.16, 1.44]], SMOOTH)
	var cord := _solid(EBONY, hat, FINE)
	cord.blob(Vector3.UP * 1.486, Vector3(0.148, 0.069, 0.148))
	var drop := Vector3(1.246, 1.019, -0.49)
	cord.tube([
		Vector3.UP * 1.5, Vector3(0.815, 1.502, -0.36),
		Vector3(1.172, 1.44, -0.465), Vector3(1.24, 1.34, -0.48), drop,
	], [0.055, 0.05, 0.052, 0.05, 0.049])
	_tuft(hat.translated_local(drop), EBONY, "#484456", 0.89)


func _tuft(at: Transform3D, silk: String, shine: String, length: float) -> void:
	var tassel := _solid(silk, at, FINE)
	tassel.blob(Vector3.ZERO, Vector3(0.115, 0.124, 0.115))
	for i in 9:
		var out := _level(TAU * i / 9)
		var start := out * 0.044
		var end := out * 0.148 + Vector3.DOWN * (length + 0.036 * sin(i))
		var path := [start, start.lerp(end, 0.36), end]
		_solid(shine if i % 3 == 0 else silk, at, BARE).tube(path, [0.051, 0.076, 0.067], 6)


func _ak_kalpak() -> void:
	var hat := _on_top(1.32, -0.044, 0.03, 0.0)
	_shape(_solid(MILK, hat), [
		[0.0, 0.0], [1.34, 0.0], [1.405, 0.13], [1.37, 0.57], [1.23, 1.52],
		[1.024, 2.068], [0.76, 2.423], [0.41, 2.61], [0.0, 2.69],
	], _square, SMOOTH)
	_shape(_solid(EBONY, hat, FINE), [
		[1.275, -0.02], [1.446, 0.0], [1.524, 0.105], [1.67, 0.717],
		[1.649, 0.793], [1.601, 0.827], [1.549, 0.807], [1.367, 0.275],
	], _split, 64)
	_shape(_solid("#726259", hat, BARE), [
		[1.635, 0.54], [1.659, 0.625],
	], _split, 64)
	for i in 4:
		_seam(hat, TAU * i / 4)
		for side: float in SIDES:
			_scroll(hat, TAU * (i + 0.5) / 4, side)
	var end := Transform3D(Basis(Vector3.BACK, PI * 0.352), Vector3(0.0, 2.723, 0.0))
	_tuft(hat * end, EBONY, "#493e3e", 0.86)


func _square(p: Vector3) -> Vector3:
	var a := atan2(p.x, p.z)
	var bend := cos(4.0 * a) * smoothstep(0.55, 2.2, p.y)
	return p + Vector3(p.x, 0.0, p.z) * 0.092 * bend


func _split(p: Vector3) -> Vector3:
	var opening := 1.0 - smoothstep(0.0, 0.52, absf(p.x))
	p.y *= 1.0 - opening * 0.953
	return p


func _seam(hat: Transform3D, angle: float) -> void:
	var path := []
	for pair: Array in [[1.4, 0.07], [1.38, 0.57], [1.25, 1.53], [1.024, 2.068],
			[0.76, 2.423], [0.41, 2.61], [0.0, 2.69]]:
		path.append(_square(_level(angle) * pair[0] + Vector3.UP * pair[1]))
	_solid(EBONY, hat, BARE).tube(path, [0.043, 0.05, 0.052, 0.049, 0.04, 0.038, 0.03], 6)


func _scroll(hat: Transform3D, centre: float, side: float) -> void:
	var path := []
	var points := [
		[0.0, 0.76], [0.07, 1.05], [0.26, 1.28], [0.384, 1.385], [0.468, 1.573],
		[0.42, 1.748], [0.256, 1.852], [0.157, 1.791], [0.156, 1.647], [0.264, 1.564],
	]
	for row: Array in points:
		var y: float = row[1]
		var r := 1.39 - (y - 0.57) * 0.15 - maxf(y - 1.52, 0.0) * 0.23
		path.append(_square(_level(centre + side * row[0]) * r + Vector3.UP * y))
	_solid(EBONY, hat, BARE).tube(path, [0.047, 0.083, 0.072, 0.047,
			0.05, 0.071, 0.06, 0.044, 0.045, 0.074], 6)


func _tymak() -> void:
	var hat := _on_top(1.58, 0.0, 0.06, 0.0)
	_solid("#583234", hat).lathe([
		[0.0, 0.0], [1.594, 0.0], [1.675, 0.33], [1.54, 0.805],
		[1.18, 1.37], [0.586, 1.82], [0.0, 2.06],
	], ROUND)
	for i in 6:
		var out := _level(TAU * i / 6)
		var path := [
			out * 1.571 + Vector3.UP * 0.786, out * 1.182 + Vector3.UP * 1.384,
			out * 0.59 + Vector3.UP * 1.839, Vector3.UP * 2.064,
		]
		_solid("#dfa755", hat, BARE).tube(path, [0.052, 0.052, 0.046, 0.032], 6)
	_shape(_solid(FOX, hat), [
		[1.5, 0.0], [1.652, 0.01], [1.91, 0.17], [1.95, 0.49],
		[1.83, 0.798], [1.616, 0.958], [1.365, 0.952],
	], _fox, 64)
	for side: float in SIDES:
		_ear_flap(hat, side)
	var neck := _solid(FOX, hat, FINE)
	neck.blob(Vector3(0.0, -0.29, 1.982), Vector3(1.656, 1.23, 0.489), 24, 12)


func _fox(p: Vector3) -> Vector3:
	var a := atan2(p.x, p.z)
	p.y += 0.19 * smoothstep(0.5, 1.2, absf(p.x)) - 0.135 * p.z
	p.y -= 0.17 * exp(-6.0 * p.x * p.x)
	var hair := 0.026 * cos(a * 25.0 + p.y * 5.0) + 0.014 * sin(a * 14.0 + p.y)
	return p + Vector3(p.x, 0.0, p.z) * hair


func _ear_flap(hat: Transform3D, side: float) -> void:
	var tilt := Basis(Vector3.BACK, side * 0.285)
	var at := hat * Transform3D(tilt, Vector3(1.928 * side, -0.371, 0.24))
	var hide := _solid("#583234", at, FINE)
	hide.blob(Vector3(side * 0.139, 0.0, 0.14), Vector3(0.243, 1.268, 1.04), 20, 12)
	var fur := _solid(FOX, at, FINE)
	for i in 7:
		var centre := Vector3(side * 0.138, 0.613 - i * 0.307, -0.758)
		fur.blob(centre, Vector3(0.34, 0.37, 0.404 + 0.053 * cos(i)), 9, 6)
	fur.blob(Vector3(0.0, -1.168, 0.0), Vector3(0.31, 0.365, 0.963), 12, 6)
