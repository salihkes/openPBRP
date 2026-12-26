# Naval, aviation and peacekeeping headwear.
extends "res://tools/headgear_parts.gd"

const BLUE := "#328dc4"
const HIDE := "#553323"
const BINDING := "#a4784b"
const ALLOY := "#b2b9bb"


func _anchor(at: Transform3D, tone: String) -> void:
	var metal := _solid(tone, at, BADGE)
	metal.box(Vector3.ZERO, Vector3(0.062, 0.417, 0.056))
	metal.box(Vector3.UP * 0.107, Vector3(0.274, 0.043, 0.046))
	var hoop := at * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.UP * 0.229)
	_solid(tone, hoop, BADGE).lathe([
		[0.042, -0.021], [0.087, -0.021], [0.087, 0.021], [0.042, 0.021],
	], 12)
	for side: float in SIDES:
		var end := [[0.0, -0.156], [0.156, -0.114], [0.137, -0.077], [0.256, -0.021],
				[0.225, -0.175], [0.192, -0.153], [0.0, -0.247]]
		_stamp(metal, end.map(func(p): return [p[0] * side, p[1]]))


func _sailor_cap() -> void:
	var hat := _on_top(1.33, -0.111, 0.077, 0.0, -0.1)
	_solid(Service.NAVY, hat).lathe([
		[0.0, 0.0], [1.356, 0.0], [1.426, 0.053], [1.413, 0.477], [1.32, 0.553],
	], AROUND)
	_solid(Service.CANVAS, hat).lathe([
		[1.17, 0.391], [1.652, 0.438], [1.832, 0.629], [1.844, 0.79], [1.735, 0.913],
		[1.38, 0.963], [0.0, 1.008],
	], AROUND)
	_solid("#c5c9ca", hat, BARE).lathe([
		[1.823, 0.622], [1.854, 0.676], [1.837, 0.709],
	], AROUND)
	_anchor(hat * Transform3D(Basis.IDENTITY * 0.761, Vector3(0.0, 0.251, -1.451)), GILT)
	for side: float in SIDES:
		var ribbon := _solid(Service.NAVY, hat, FINE)
		var start := Vector3(0.17 * side, 0.207, 1.382)
		var tilt := Basis(Vector3.UP, side * 0.287) * Basis(Vector3.RIGHT, 0.655)
		ribbon.box(start + tilt.z * 0.566, Vector3(0.278, 0.053, 1.241), tilt)
		_solid(GILT, hat, BARE).box(start + tilt.z * 1.078, Vector3(0.286, 0.065, 0.055), tilt)


func _navy_cap() -> void:
	var hat := _peaked_cap(Service.CANVAS, Service.NAVY)
	var badge := hat * Transform3D(Basis(Vector3.RIGHT, -0.303), Vector3(0.0, 0.756, -1.785))
	_disc(badge, Service.NAVY, 0.347, 0.051, BADGE, 0.122)
	_anchor(badge.translated_local(Vector3.FORWARD * 0.093), GILT)
	var braid := _solid(BRASS, hat, BARE)
	for side: float in SIDES:
		for i in 7:
			var a := side * (0.191 + 0.116 * i)
			var turn := Basis(Vector3.UP, -a + side * 0.672)
			var span := _peak(a)
			var tip := _level(a) * (1.581 + span.x * 0.596) + Vector3.UP * (0.098 + span.y * 0.55)
			braid.blob(tip, Vector3(0.144, 0.044, 0.057), 8, 4, turn)


func _flight_cap() -> void:
	var hat := _on_top(1.785, -0.071, 0.024, 0.0)
	var hood := _solid(HIDE, hat)
	_brim(hood, DOME, _leather_cut)
	_brim(_solid("#b98655", hat, FINE), [
		[1.735, 0.058, 1.0], [1.958, -0.046, 1.0], [1.999, 0.014, 1.0],
		[1.973, 0.122, 0.93], [1.865, 0.171, 0.88],
	], _leather_cut)
	for side: float in SIDES:
		for turn: float in [0.641, 2.445]:
			_cap_seam(hat, side * turn, _leather_cut)
		_earpiece(hat, side, HIDE, BINDING)


func _leather_cut(a: float) -> Vector2:
	var drop := smoothstep(0.576, 1.246, absf(a))
	return Vector2(0.17, -0.753) * drop


func _cap_seam(hat: Transform3D, angle: float, cut: Callable) -> void:
	var bend: Vector2 = cut.call(angle)
	var path := []
	for row: Array in DOME:
		var p: Vector3 = _level(angle) * (row[0] + bend.x * row[2])
		p.y += row[1] + bend.y * row[2]
		path.append(p + _shell_normal(p) * 0.01)
	_solid("#925c36", hat, BARE).pipe(path, 0.031, 6)


func _earpiece(hat: Transform3D, side: float, colour: String, edge: String) -> void:
	var turn := Basis(Vector3.UP, -side * 1.485)
	var at := hat * Transform3D(turn, Vector3(side * 1.965, -0.263, -0.147))
	_disc(at, BLACK, 0.516, 0.115, FINE, 0.168)
	_disc(at, edge, 0.455, 0.168, BARE, 0.093)
	_disc(at, colour, 0.367, 0.19, BARE)
	_disc(at, BLACK, 0.158, 0.244, BARE, 0.105)
	for a: float in [0.0, PI, PI * 0.5, -PI * 0.5]:
		_disc(at.translated_local(Vector3(cos(a), sin(a), 0.0) * 0.284),
				ALLOY, 0.043, 0.213, BARE)


func _peacekeeper_helmet() -> void:
	var hat := _on_top(1.79, -0.24, 0.025, 0.0)
	_brim(_solid(BLUE, hat), DOME, _ear_cut)
	_brim(_solid("#216388", hat, FINE), [
		[1.67, 0.029, 1.0], [1.932, -0.068, 1.0], [1.989, -0.006, 1.0],
		[1.968, 0.078, 1.0], [1.905, 0.13, 0.93],
	], _ear_cut)
	var print_at := hat * Transform3D(Basis(Vector3.RIGHT, 0.431), Vector3(0, 0.531, -1.886))
	_letters(print_at)
	for side: float in SIDES:
		var out := _level(side * 1.391)
		var badge := hat * Transform3D(Basis(Vector3.UP, -side * 1.391),
				out * 1.946 + Vector3.UP * 0.171)
		_disc(badge, "#2175aa", 0.319, 0.054, BADGE, 0.112)
		_globe(badge.translated_local(Vector3.FORWARD * 0.081), Service.CANVAS)


func _letters(at: Transform3D) -> void:
	var decal := _solid(Service.CANVAS, at, BADGE)
	_stamp(decal, [
		[0.071, 0.311], [0.196, 0.311], [0.196, -0.137], [0.24, -0.19],
		[0.386, -0.19], [0.427, -0.137], [0.427, 0.311], [0.552, 0.311],
		[0.552, -0.204], [0.453, -0.312], [0.168, -0.312], [0.071, -0.204],
	], 0.222, 0.032)
	_stamp(decal, [
		[-0.544, -0.31], [-0.544, 0.309], [-0.416, 0.309], [-0.416, -0.093],
		[-0.174, 0.309], [-0.043, 0.309], [-0.043, -0.31], [-0.17, -0.31],
		[-0.17, 0.091], [-0.41, -0.31],
	], 0.222, 0.032)


func _globe(at: Transform3D, metal: String) -> void:
	var wire := _solid(metal, at, BADGE)
	var ring := at.rotated_local(Vector3.RIGHT, -PI * 0.5)
	for radius: float in [0.09, 0.179]:
		_solid(metal, ring, BADGE).lathe([[radius, -0.02], [radius, 0.019],
				[radius - 0.023, 0.019], [radius - 0.023, -0.02]], 16)
	for i in 4:
		wire.box(Vector3.ZERO, Vector3(0.347, 0.016, 0.022), Basis(Vector3.BACK, i * PI / 4))
	for side: float in SIDES:
		for i in 6:
			var turn := Basis(Vector3.BACK, side * (i * 0.434 + 0.214))
			wire.blob(turn * Vector3.DOWN * 0.248, Vector3(0.071, 0.031, 0.017), 6, 3,
					turn * Basis(Vector3.BACK, -0.431 * side))


func _peacekeeper_beret() -> void:
	var hat := _on_top(1.35, -0.113, 0.009, 0.0)
	_solid(BLACK, hat, FINE).lathe([[0.0, 0.0], [1.402, 0.0], [1.42, 0.089], [1.22, 0.15]], AROUND)
	_brim(_solid(BLUE, hat), [
		[1.28, 0.083, 0.0], [1.528, 0.208, 0.296], [1.676, 0.376, 0.714],
		[1.829, 0.691, 1.0], [1.644, 0.857, 1.0], [1.043, 0.945, 0.671], [0.0, 0.993, 0.0],
	], _beret_sag)
	var turn := Basis(Vector3.UP, 0.391) * Basis(Vector3.RIGHT, -0.327)
	var pin := hat * Transform3D(turn, Vector3(-0.61, 0.488, -1.496))
	_disc(pin, "#203b50", 0.328, 0.094, BADGE, 0.187)
	_globe(pin.translated_local(Vector3.FORWARD * 0.118), GILT)


func _beret_sag(a: float) -> Vector2:
	return Vector2(0.396 * sin(a), -0.759 * maxf(0.0, sin(a)))


func _boonie_hat() -> void:
	var hat := _on_top(1.445, -0.124, 0.028, 0.0, 0.041)
	var shell := Solid.new()
	_brim(shell, [
		[0.0, 0.078, 0.0], [1.59, -0.011, 0.183], [2.103, -0.123, 0.686],
		[2.478, -0.244, 1.0], [2.488, -0.152, 1.0], [2.083, 0.019, 0.688],
		[1.514, 0.113, 0.123], [1.498, 0.323, 0.0], [1.374, 0.718, 0.0],
		[1.312, 1.008, 0.033], [1.213, 1.07, 0.091], [0.0, 1.096, 0.0],
	], _waves)
	_camouflage(shell, _shell_normal, WOODLAND, hat)
	_brim(_solid("#434632", hat, FINE), [
		[2.453, -0.26, 1.0], [2.502, -0.238, 1.0], [2.496, -0.142, 1.0], [2.451, -0.117, 1.0],
	], _waves)
	_solid("#4a512f", hat, BARE).lathe([[1.53, 0.166], [1.458, 0.474]], AROUND)
	for i in 18:
		var a := TAU * i / 18
		var turn := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, 0.218)
		var p := _level(a) * 1.514 + Vector3.UP * 0.311
		_solid("#72774c", hat, FINE).box(p, Vector3(0.136, 0.377, 0.061), turn)
	for side: float in SIDES:
		for a: float in [1.23, 1.783]:
			var turn := Basis(Vector3.UP, -a * side) * Basis(Vector3.RIGHT, 0.19)
			var hole := hat * Transform3D(turn, _level(a * side) * 1.365 + Vector3.UP * 0.735)
			_disc(hole, "#928351", 0.089, 0.056, BARE, 0.095)
			_disc(hole, BLACK, 0.052, 0.069, BARE)


func _waves(a: float) -> Vector2:
	return Vector2(0.075 * cos(a * 3.0), 0.222 * sin(a * 3.0) + 0.096 * cos(a * 5.0))


func _flight_helmet() -> void:
	var hat := _on_top(1.783, -0.132, 0.044, 0.0)
	_brim(_solid("#dde2ed", hat), DOME, _leather_cut)
	_brim(_solid("#30333c", hat, FINE), [
		[1.744, 0.081, 1.0], [1.954, -0.042, 1.0], [1.971, 0.073, 0.971], [1.911, 0.128, 0.94],
	], _leather_cut)
	for side: float in SIDES:
		_earpiece(hat, side, "#2b3447", ALLOY)
	var visor := hat * Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(0.0, 0.543, -1.937))
	_canopy(visor, BLACK, 1.0, FINE)
	_canopy(visor.translated_local(Vector3.FORWARD * 0.069), "#344f68", 0.889, BARE)
	var glare := _solid("#80bad3", visor.translated_local(Vector3.FORWARD * 0.119), BARE)
	_stamp(glare, [[-1.24, 0.123], [-1.076, 0.31], [-0.77, 0.31], [-0.996, -0.161]],
			0.296, 0.021)
	_stamp(glare, [[0.518, 0.288], [1.008, 0.288], [1.081, 0.205], [0.345, 0.205]],
			0.296, 0.021)


func _canopy(at: Transform3D, colour: String, size: float, ink: float) -> void:
	var lens := _solid(colour, at, ink)
	var rows := []
	for i in range(-9, 10):
		var x := i * 0.161 * size
		var z := x * x * 0.296
		var height := (0.461 - 0.233 * smoothstep(5.0, 9.0, absf(i))) * size
		rows.append(PackedVector3Array([
			Vector3(x, -height, z), Vector3(x, height, z),
			Vector3(x, height, z + 0.167), Vector3(x, -height, z + 0.167),
		]))
	for row: PackedVector3Array in rows:
		var base := lens.points.size()
		for point in row:
			lens.at(point)
		if base == 0:
			lens.quad(0, 1, 2, 3, Vector3.LEFT)
			continue
		var edges := [Vector3.FORWARD, Vector3.UP, Vector3.BACK, Vector3.DOWN]
		for j in 4:
			var a := base + j
			var b := base + (j + 1) % 4
			lens.quad(a - 4, b - 4, b, a, edges[j])
	var last := lens.points.size() - 4
	lens.quad(last, last + 1, last + 2, last + 3, Vector3.RIGHT)
