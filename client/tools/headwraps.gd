# Draped headcloths, wound turbans and woven caps for the wardrobe.
extends "res://tools/hat_trimmings.gd"

const PORCELAIN := "#fff7ea"
const INDIGO := "#133e83"
const SAPPHIRE := "#215cb3"
const SUNSET := "#ec5427"
const SAFFRON := "#ffb522"
const GARNET := "#be2141"
const WEFT := 96
const WARP := 42


func _ghutra() -> void:
	_headcloth(false)


func _keffiyeh() -> void:
	_headcloth(true)


func _headcloth(checks: bool) -> void:
	var fabric := [_solid(PORCELAIN), _solid("#d73743"), _solid("#9c1f39"), _solid("#f59288")]
	var seams := [{}, {}, {}, {}]
	for i in WEFT:
		var a := TAU * i / WEFT
		var b := TAU * (i + 1) / WEFT
		for j in WARP:
			var index := _weave(i, j) if checks else 0
			_cell(fabric[index], seams[index], i, j)
		_hem(a, b, fabric[2] if checks else fabric[0])
	var cord := _skin_solid("#20202a", FINE)
	for y: float in [0.415, 0.479]:
		var loop := []
		for i in SMOOTH + 1:
			loop.append(_fold(TAU * i / SMOOTH, y) + _level(TAU * i / SMOOTH) * 0.083)
		cord.pipe(loop, 0.094)


func _weave(i: int, j: int) -> int:
	if j == WARP - 2:
		return 2
	if j == WARP - 1:
		return 0
	if j == WARP - 3 or i % 12 == 0:
		return 1
	if (i + j) % 4 == 0:
		return 2 if (i + 4 - j) % 4 == 0 else 1
	return 3 if (i + 4 - j) % 4 == 0 else 0


# Until the agal the cloth is close to the skin. Below, it falls along both sides and back.
func _fold(angle: float, t: float) -> Vector3:
	var out := _level(angle)
	var phase := minf(t, 0.537) * 1.969
	var side := smoothstep(0.48, 1.18, absf(wrapf(angle, -PI, PI)))
	var tail := maxf(0.0, t - 0.537) / 0.463
	var ripples := sin(13.0 * angle + t) + 0.45 * sin(18.0 * angle - t)
	var direction := out * sin(phase) + Vector3.UP * cos(phase)
	var high := 0.132 + 0.064 * (1.0 - t) + 0.026 * ripples * sin(phase)
	var point := _on(direction, high)
	var drop := side * (1.75 + 0.21 * cos(3.0 * angle) + 0.16 * sin(7.0 * angle))
	var spread := 0.16 + side * (0.31 + 0.12 * ripples + 0.362 * (1.0 - tail))
	return point + out * spread * tail + Vector3.DOWN * (0.12 + drop) * tail


func _cell(cloth: Solid, seams: Dictionary, i: int, j: int) -> void:
	var a := _corner(cloth, seams, i, j)
	var b := _corner(cloth, seams, i + 1, j)
	var c := _corner(cloth, seams, i + 1, j + 1)
	var d := _corner(cloth, seams, i, j + 1)
	cloth.quad(a, b, c, d, cloth.points[a])


func _corner(cloth: Solid, seams: Dictionary, i: int, j: int) -> int:
	var key := Vector2i(i % WEFT, j)
	if seams.has(key):
		return seams[key]
	var t := float(j) / WARP
	var angle := TAU * key.x / WEFT
	var p := _fold(angle, t)
	var normal := p.normalized().lerp(_level(angle), smoothstep(0.53, 0.75, t))
	seams[key] = cloth.at(p, normal.normalized())
	return seams[key]


func _hem(a: float, b: float, cloth: Solid) -> void:
	var x := _fold(a, 1.0)
	var y := _fold(b, 1.0)
	var start := cloth.at(x)
	cloth.at(y)
	cloth.at(_on(y, -0.01))
	cloth.at(_on(x, -0.01))
	cloth.quad(start, start + 1, start + 2, start + 3, Vector3.DOWN)


func _dastar() -> void:
	var hat := _on_top(1.43, -0.08, 0.05)
	_solid(INDIGO, hat).lathe([
		[0.0, -0.03], [1.32, -0.02], [1.329, 0.29], [1.315, 1.05],
		[1.26, 1.49], [1.04, 1.63], [0.57, 1.76], [0.0, 1.8],
	], SMOOTH)
	_solid("#f0c469", hat, BARE).lathe([[1.414, -0.07], [1.49, 0.0], [1.52, 0.125]], SMOOTH)
	for j in 6:
		var r := 1.49 + 0.205 * sin(PI * (j + 1) / 7.0) - 0.02 * j
		var y := 0.17 + j * 0.235
		_shape(_solid(SAPPHIRE if j % 2 else "#174994", hat, FINE), [
			[r - 0.21, y - 0.068], [r, y - 0.035], [r + 0.07, y + 0.043],
			[r + 0.06, y + 0.181], [r - 0.012, y + 0.273], [r - 0.25, y + 0.32],
		], _chevron_fold.bind(j), SMOOTH)


func _chevron_fold(p: Vector3, layer: int) -> Vector3:
	var front := smoothstep(-0.34, 1.36, -p.z)
	var direction := 1.0 if layer % 2 else -1.0
	var crease := absf(p.x + 0.096 * direction)
	p.y += 0.139 + front * (0.421 * crease - 0.287 + p.x * 0.105 * direction)
	p.z *= 0.961
	return p


func _pagri() -> void:
	var hat := _on_top(1.49, -0.036, 0.021, 0.0, 0.088)
	_solid(GARNET, hat).lathe([
		[0.0, 0.0], [1.41, 0.0], [1.65, 0.52], [1.47, 1.48], [1.23, 1.67],
		[0.69, 1.79], [0.0, 1.823],
	], SMOOTH)
	var colours := [GARNET, SUNSET, SAFFRON, GARNET, SUNSET, SAFFRON]
	for i in colours.size():
		var tilt := Basis(Vector3.BACK, 0.199 if i < 3 else -0.206)
		var loop := hat * Transform3D(tilt, Vector3.UP * (0.285 + 0.21 * i))
		var r := 1.69 + sin(PI * i / 5) * 0.18 - i * 0.029
		_solid(colours[i], loop, FINE).lathe([
			[r - 0.42, -0.22], [r - 0.08, -0.213], [r, -0.1], [r, 0.041],
			[r - 0.12, 0.232], [r - 0.51, 0.29],
		], SMOOTH)
		_solid(CREAM, loop, BARE).lathe([[r + 0.012, -0.087], [r + 0.014, -0.055]], SMOOTH)
	_fan_pleats(_facing_out(hat, 1.49, 1.49, 0.49))


func _fan_pleats(at: Transform3D) -> void:
	for i in 7:
		var turn := Basis(Vector3.BACK, (i - 3) * 0.228 - 0.16)
		var centre := turn * Vector3.UP * 0.533
		var silk := _solid(GARNET if i % 2 else SUNSET, at, FINE)
		silk.blob(centre, Vector3(0.163, 0.638, 0.1), 8, 5, turn)
		var piping := _solid(SAFFRON, at, BARE)
		piping.tube([centre + Vector3.FORWARD * 0.1, centre * 2.05], [0.031, 0.055], 6)
	_jewel(at.translated_local(Vector3.FORWARD * 0.36), GARNET, Vector2(0.205, 0.238))


func _gandhi_cap() -> void:
	var at := _on_top(1.35, -0.119, 0.01, 0.0, 0.062)
	_shape(_solid(PORCELAIN, at), [
		[0.0, 0.0], [1.45, 0.0], [1.52, 0.06], [1.53, 0.84], [1.495, 0.958],
		[1.42, 1.01], [1.24, 0.96], [1.172, 0.729], [0.0, 0.735],
	], _boat, SMOOTH)
	_shape(_solid("#d5cfba", at, BARE), [[1.533, 0.082], [1.547, 0.116]], _boat, SMOOTH)


func _boat(p: Vector3) -> Vector3:
	p.x *= 0.87 - 0.161 * absf(p.z)
	p.z *= 1.119
	p.y += p.z * p.z * (0.097 * p.y - 0.041)
	return p


func _fila() -> void:
	var at := _on_top(1.357, -0.015, -0.045, 0.0, -0.064)
	_shape(_solid("#722840", at), [
		[0.0, -0.017], [1.33, -0.017], [1.49, 0.049], [1.52, 0.44], [1.46, 0.78],
		[1.413, 1.203], [1.293, 1.48], [1.093, 1.539], [0.572, 1.461], [0.0, 1.378],
	], _lean, SMOOTH)
	for j in 5:
		var r := 1.529 - maxf(0.0, j - 1.0) * 0.04
		var y := 0.189 + 0.24 * j
		var colour := "#193455" if j % 2 else "#e09a61"
		_shape(_solid(colour, at, BARE), [[r, y], [r + 0.018, y + 0.091]], _lean, SMOOTH)
		var gold := _solid("#f3c383", at, BARE)
		_shape(gold, [[r + 0.01, y - 0.042], [r + 0.021, y - 0.013]], _lean, SMOOTH)


func _lean(p: Vector3) -> Vector3:
	var fold := smoothstep(0.35, 1.65, p.y)
	p.y -= 0.461 * fold * p.x
	p.x += 0.715 * fold
	p.z *= 0.961 - fold * 0.18
	return p
