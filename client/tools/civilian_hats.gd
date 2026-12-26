# Models felt, straw, cloth and ceremonial headwear on the countryball.
extends "res://tools/hat_trimmings.gd"

const NAVY := "#1e3156"
const LEATHER := "#562d21"
const STRAW := "#ecbe72"
const VELVET := "#70213b"
const PEAKS := 8


func _cowboy() -> void:
	var hat := _on_top(1.14, -0.08, -0.01, 0.0, -0.055)
	var felt := _solid("#b96d3c", hat)
	_shape(felt, [
		[0.0, -0.02], [1.12, -0.02], [1.51, -0.03], [1.8, 0.0], [2.04, 0.03],
		[2.09, 0.07], [2.08, 0.14], [2.03, 0.16], [1.8, 0.13], [1.52, 0.1],
		[1.18, 0.1], [1.11, 0.15], [1.02, 1.03], [0.93, 1.23], [0.82, 1.31],
		[0.64, 1.34], [0.42, 1.31], [0.19, 1.26], [0.0, 1.25],
	], _western)
	_shape(_solid("#754028", hat, BARE), [
		[2.081, 0.05], [2.105, 0.07], [2.101, 0.13], [2.069, 0.15],
	], _western)
	_solid(LEATHER, hat, FINE).lathe([
		[1.09, 0.16], [1.15, 0.18], [1.125, 0.45], [1.06, 0.46],
	], ROUND)
	for angle: float in [-0.9, 0.0, 0.9]:
		var pin := _facing_out(hat, 1.15, 0.31, angle)
		_jewel(pin, "#148684", Vector2(0.18, 0.15))


func _western(point: Vector3) -> Vector3:
	var side := maxf(absf(point.x) - 1.18, 0.0)
	point.y += 0.89 * side * side - 0.25 * maxf(-point.z - 1.14, 0.0)
	point.y -= 0.29 * smoothstep(0.46, 1.26, point.y) * exp(-13.0 * point.x * point.x)
	point.x *= 1.0 - 0.12 * side
	return point


func _boater() -> void:
	var hat := _on_top(1.23, -0.09, 0.045, 0.0, 0.085)
	_solid(STRAW, hat).lathe([
		[0.0, -0.02], [1.84, -0.02], [1.9, 0.01], [1.9, 0.09], [1.85, 0.12],
		[1.28, 0.12], [1.24, 0.15], [1.19, 0.97], [1.14, 1.05],
		[1.04, 1.07], [0.0, 1.07],
	], ROUND)
	_solid(NAVY, hat, FINE).lathe([
		[1.23, 0.15], [1.27, 0.16], [1.25, 0.53], [1.2, 0.54],
	], ROUND)
	_solid("#b32838", hat, BARE).lathe([[1.28, 0.27], [1.27, 0.42]], ROUND)
	_bow(_facing_out(hat, 1.29, 0.35, 1.02), NAVY)
	var weave := _solid("#cc934b", hat, BARE)
	for r: float in [0.33, 0.64, 0.97]:
		weave.lathe([[r + 0.04, 1.07], [r + 0.02, 1.088], [r, 1.07]], ROUND)


func _bowler() -> void:
	var hat := _on_top(1.21, -0.08, 0.01, 0.01, -0.04)
	_solid("#292836", hat).lathe([
		[0.0, 0.0], [1.28, 0.0], [1.54, 0.04], [1.66, 0.16], [1.66, 0.28],
		[1.62, 0.32], [1.54, 0.3], [1.5, 0.2], [1.38, 0.14], [1.25, 0.14],
		[1.24, 0.48], [1.21, 0.78], [1.11, 1.01], [0.93, 1.21],
		[0.68, 1.35], [0.39, 1.43], [0.0, 1.46],
	], ROUND)
	_solid("#842840", hat, FINE).lathe([
		[1.23, 0.21], [1.28, 0.22], [1.27, 0.56], [1.21, 0.58],
	], ROUND)
	_bow(_facing_out(hat, 1.29, 0.44, 0.99), "#a83b54")


func _fedora() -> void:
	var hat := _on_top(1.16, -0.095, -0.01, 0.0, 0.09)
	_shape(_solid("#9f836a", hat), [
		[0.0, -0.04], [1.16, -0.04], [1.54, -0.03], [1.83, 0.02],
		[1.87, 0.07], [1.85, 0.13], [1.78, 0.15], [1.54, 0.1], [1.18, 0.1],
		[1.15, 0.17], [1.13, 0.52], [1.1, 0.85], [1.06, 1.1], [0.98, 1.25],
		[0.89, 1.29], [0.78, 1.25], [0.68, 1.1], [0.56, 1.03], [0.0, 1.02],
	], _pinched)
	_solid("#3b2824", hat, FINE).lathe([
		[1.13, 0.13], [1.19, 0.15], [1.17, 0.51], [1.11, 0.53],
	], ROUND)
	var pin := _facing_out(hat, 1.17, 0.34, 0.9)
	var feather := pin.rotated_local(Vector3.BACK, -0.53)
	_solid("#bf3930", feather, FINE).blob(Vector3.UP * 0.55, Vector3(0.17, 0.54, 0.05))
	var quill := [Vector3(0.0, 0.0, -0.05), Vector3(0.0, 0.93, -0.05)]
	_solid(STRAW, feather, BARE).tube(quill, [0.022, 0.009], 5)
	_bow(pin, LEATHER)


func _pinched(point: Vector3) -> Vector3:
	var radius := Vector2(point.x, point.z).length()
	var edge := smoothstep(1.18, 1.93, radius)
	point.y += edge * (0.09 + point.z * 0.16)
	var pinch := smoothstep(0.52, 0.92, point.y) * smoothstep(0.05, 0.68, -point.z)
	point.x *= 1.0 - 0.42 * pinch
	point.y -= 0.23 * pinch * absf(point.x)
	return point


func _baseball_cap() -> void:
	var hat := _on_top(1.42, -0.05, 0.09, 0.0, 0.0)
	var dome := [
		[1.46, 0.0], [1.46, 0.28], [1.39, 0.67], [1.22, 0.97],
		[0.93, 1.17], [0.55, 1.31], [0.0, 1.36],
	]
	_solid("#c53339", hat).lathe([[0.0, 0.0]] + dome, ROUND)
	_shape(_solid(NAVY, hat), [
		[1.27, 0.0], [1.48, 0.0], [1.51, 0.02], [1.51, 0.1], [1.48, 0.12],
		[1.45, 0.12],
	], _bill)
	var seams := _solid("#891e2e", hat, BARE)
	for i in 6:
		var out := _level((i + 0.5) * TAU / 6.0)
		var path := []
		for row: Array in dome:
			path.append(out * row[0] + Vector3.UP * row[1])
		seams.pipe(path, 0.022, 5)
	_solid(NAVY, hat, FINE).blob(Vector3.UP * 1.36, Vector3(0.13, 0.08, 0.13))
	var logo := _facing_out(hat, 1.41, 0.61, 0.0).rotated_local(Vector3.RIGHT, 0.29)
	_solid(CREAM, logo, FINE).blob(Vector3.ZERO, Vector3(0.36, 0.35, 0.068), 16, 6)
	_star(_solid(NAVY, logo, BARE))


func _bill(point: Vector3) -> Vector3:
	var out := smoothstep(1.45, 1.48, point.length())
	var front := smoothstep(0.62, 1.31, -point.z)
	point.z -= out * front * 0.97
	point.y -= out * front * (0.21 + point.x * point.x * 0.19)
	return point


func _star(patch: Solid) -> void:
	var middle := Vector3.FORWARD * 0.08
	var centre := patch.at(middle, Vector3.FORWARD)
	for i in 10:
		var angle := i * TAU / 10.0
		var size := 0.27 if i % 2 == 0 else 0.13
		patch.at(middle + Vector3(sin(angle), cos(angle), 0.0) * size, Vector3.FORWARD)
	for i in 10:
		patch.tri(centre, centre + i + 1, centre + (i + 1) % 10 + 1, Vector3.FORWARD)


func _beanie() -> void:
	var hat := _on_top(1.65, 0.01, 0.0, 0.0)
	_solid("#bc2e41", hat).lathe([
		[1.39, 0.05], [1.7, 0.05], [1.69, 0.46], [1.57, 0.82], [1.39, 1.1],
		[1.09, 1.34], [0.71, 1.5], [0.33, 1.57], [0.0, 1.59],
	], ROUND)
	_solid("#8d203b", hat).lathe([
		[1.5, 0.04], [1.73, -0.04], [1.84, 0.03], [1.88, 0.13], [1.84, 0.39],
		[1.76, 0.49], [1.59, 0.49],
	], ROUND)
	var knit := _solid(CREAM, hat, BARE)
	knit.lathe([[1.636, 0.67], [1.602, 0.77]], ROUND)
	knit.lathe([[1.58, 0.83], [1.525, 0.91]], ROUND)
	for i in 20:
		var angle := TAU * i / 20.0
		var base := _level(angle) * 1.86 + Vector3.UP * 0.22
		var turn := Basis(Vector3.UP, -angle) * Basis(Vector3.BACK, PI * 0.25)
		knit.box(base, Vector3(0.19, 0.19, 0.07), turn)
	_solid(CREAM, hat).blob(Vector3.UP * 1.8, Vector3.ONE * 0.37, 14, 8)


func _crown() -> void:
	var hat := _on_top(1.17, 0.07, 0.08, 0.0, -0.05)
	var band := _solid("#dc932b", hat)
	band.lathe([
		[0.0, 0.0], [1.1, 0.0], [1.22, 0.1], [1.33, 0.67], [1.19, 0.72], [0.0, 0.72],
	], ROUND)
	_solid(VELVET, hat).lathe([
		[1.25, 0.61], [1.18, 0.92], [0.91, 1.07], [0.54, 1.12], [0.0, 1.13],
	], ROUND)
	_shape(_solid(BRASS, hat), [
		[1.25, 0.47], [1.34, 0.53], [1.4, 0.8], [1.35, 0.85], [1.27, 0.8], [1.2, 0.48],
	], _tines, PEAKS * 6)
	var gold := _solid("#ffdc6d", hat, FINE)
	gold.lathe([[1.17, 0.11], [1.28, 0.14], [1.29, 0.23], [1.23, 0.26]], ROUND)
	gold.lathe([[1.31, 0.52], [1.39, 0.54], [1.4, 0.62], [1.32, 0.64]], ROUND)
	for i in PEAKS:
		var angle := i * TAU / PEAKS
		var colour := "#ba1840" if i % 2 == 0 else "#16788d"
		var tip := _level(angle) * 1.56 + Vector3.UP * 1.54
		gold.blob(tip, Vector3.ONE * 0.13, 8, 4)
		_jewel(_facing_out(hat, 1.34, 0.73, angle), colour, Vector2(0.17, 0.24))


func _tines(point: Vector3) -> Vector3:
	var angle := atan2(point.x, -point.z)
	var wave := (cos(PEAKS * angle) + 1.0) * 0.5
	var rise := pow(wave, 1.9) * smoothstep(0.53, 0.8, point.y)
	return point + (Vector3.UP * 0.67 + _level(angle) * 0.19) * rise


func _hard_hat() -> void:
	var hat := _on_top(1.56, -0.14, 0.01, 0.0)
	_shape(_solid("#efaf23", hat), [
		[0.0, 0.0], [1.48, 0.0], [1.74, -0.02], [1.79, 0.02], [1.79, 0.1],
		[1.76, 0.13], [1.57, 0.16], [1.55, 0.57], [1.48, 0.86], [1.27, 1.16],
		[0.96, 1.33], [0.63, 1.44], [0.0, 1.48],
	], _visor)
	_solid("#ce6c17", hat, BARE).lathe([[1.59, 0.17], [1.58, 0.29]], ROUND)
	_solid(CREAM, hat, BARE).lathe([[1.58, 0.29], [1.57, 0.42]], ROUND)
	var crest := _solid("#eb8b1e", hat, FINE)
	for x: float in [-0.62, 0.0, 0.62]:
		var size := 1.0 if x == 0.0 else 0.86
		var centre := Vector3(x, 0.79, 0.0)
		crest.blob(centre, Vector3(0.2 * size, 0.86 * size, 1.59 * size), 16, 10)
	for side: float in SIDES:
		for i in 3:
			var angle := side * (1.4 + 0.16 * i)
			var vent := _facing_out(hat, 1.51, 0.68, angle)
			_solid("#633821", vent, BARE).blob(Vector3.ZERO, Vector3(0.071, 0.113, 0.046), 8, 4)


func _visor(point: Vector3) -> Vector3:
	var radius := Vector2(point.x, point.z).length()
	var front := smoothstep(0.38, 0.93, -point.z / maxf(0.1, radius))
	var lip := front * smoothstep(1.57, 1.74, radius)
	return point + Vector3(0.0, -0.15, -0.49) * lip


func _sun_hat() -> void:
	var hat := _on_top(1.17, -0.16, 0.04, 0.0, -0.045)
	_shape(_solid("#f4d596", hat), [
		[0.0, -0.05], [1.21, -0.05], [1.58, -0.08], [1.98, -0.19], [2.3, -0.27],
		[2.36, -0.23], [2.36, -0.15], [2.31, -0.12], [1.98, -0.04],
		[1.58, 0.07], [1.22, 0.1], [1.21, 0.45], [1.16, 0.69],
		[1.0, 0.9], [0.79, 1.03], [0.43, 1.12], [0.0, 1.15],
	], _floppy, 40)
	var ribbon := "#1d807a"
	_shape(_solid(ribbon, hat, BARE), [
		[2.34, -0.25], [2.37, -0.24], [2.37, -0.14], [2.33, -0.11],
	], _floppy, 40)
	_solid(ribbon, hat, FINE).lathe([
		[1.2, 0.11], [1.26, 0.13], [1.25, 0.44], [1.18, 0.46],
	], ROUND)
	_flower(_facing_out(hat, 1.26, 0.44, 0.96))


func _floppy(point: Vector3) -> Vector3:
	var angle := atan2(point.x, point.z)
	var wave := 0.18 * cos(3.0 * angle + 0.6) + 0.15 * sin(2.0 * angle)
	var radius := Vector2(point.x, point.z).length()
	point.y += (wave + 0.11) * smoothstep(1.48, 2.41, radius)
	return point


func _flower(at: Transform3D) -> void:
	var leaves := _solid("#20614d", at, FINE)
	for side: float in SIDES:
		var turn := Basis(Vector3.BACK, 0.6 * side)
		leaves.blob(Vector3(side * 0.35, 0.11, 0.0), Vector3(0.28, 0.13, 0.07), 8, 4, turn)
	var petals := _solid("#ea5661", at, FINE)
	for i in 7:
		var turn := Basis(Vector3.BACK, TAU * i / 7.0)
		var centre := turn * Vector3(0.0, 0.21, -0.07)
		petals.blob(centre, Vector3(0.13, 0.19, 0.077), 8, 5, turn)
	_solid(BRASS, at, FINE).blob(Vector3.FORWARD * 0.16, Vector3(0.16, 0.16, 0.08))


func _chef_hat() -> void:
	var hat := _on_top(1.1, 0.05, 0.035, 0.0, 0.075)
	_solid("#dce3f0", hat).lathe([
		[0.0, 0.0], [1.01, 0.0], [1.1, 0.07], [1.15, 0.72], [1.19, 0.85],
	], ROUND)
	_solid("#94a8c4", hat, BARE).lathe([[1.125, 0.23], [1.13, 0.32]], ROUND)
	_shape(_solid("#f4f2ec", hat), [
		[0.89, 0.82], [1.11, 0.65], [1.35, 0.68], [1.53, 0.85],
		[1.61, 1.12], [1.57, 1.45], [1.41, 1.67], [1.1, 1.78],
		[0.75, 1.84], [0.42, 1.89], [0.0, 1.91],
	], _pleat, 60)


func _pleat(point: Vector3) -> Vector3:
	var angle := atan2(point.x, point.z)
	var fold := 0.095 * cos(10.0 * angle) - 0.024 * cos(20.0 * angle)
	var puff := 0.12 * sin(3.0 * angle + 1.8)
	var edge := smoothstep(0.68, 1.41, Vector2(point.x, point.z).length())
	point.y += (fold + puff) * edge * (point.y - 1.2)
	point.x *= 1.0 + fold * edge
	point.z *= 1.0 + fold * edge
	return point


func _tricorne() -> void:
	var hat := _on_top(1.19, -0.045, 0.05, 0.0, -0.035)
	_shape(_solid("#212035", hat), [
		[0.0, 0.0], [1.18, 0.0], [1.35, 0.08], [1.45, 0.23], [1.49, 0.52],
		[1.5, 0.87], [1.5, 1.01], [1.46, 1.06], [1.39, 1.04], [1.36, 0.99],
		[1.36, 0.52], [1.32, 0.31], [1.21, 0.19], [1.11, 0.2], [1.1, 0.74],
		[1.02, 1.08], [0.88, 1.29], [0.66, 1.4], [0.4, 1.45], [0.0, 1.47],
	], _cocked, 48)
	_shape(_solid(BRASS, hat, FINE), [
		[1.49, 0.84], [1.52, 0.85], [1.52, 0.98], [1.49, 0.99],
	], _cocked, 48)
	_solid("#932035", hat, BARE).lathe([[1.13, 0.21], [1.12, 0.54]], ROUND)
	var pin := _facing_out(hat, 1.52, 0.92, PI / 3.0)
	_shape(_solid("#c12a3e", pin, FINE), [
		[0.0, -0.045], [0.32, -0.045], [0.34, 0.03], [0.3, 0.08], [0.0, 0.08],
	], _rosette, 24)
	_solid(CREAM, pin, FINE).blob(Vector3.FORWARD * 0.07, Vector3(0.21, 0.21, 0.066))
	_solid(BRASS, pin, BARE).blob(Vector3.FORWARD * 0.13, Vector3(0.113, 0.113, 0.05))


func _cocked(point: Vector3) -> Vector3:
	var angle := atan2(point.x, -point.z)
	var corner := pow(0.5 + 0.5 * cos(3.0 * angle), 1.8)
	var edge := smoothstep(1.13, 1.36, Vector2(point.x, point.z).length())
	var reach := corner * edge * (0.24 + 0.53 * point.y)
	return point + _level(angle) * reach - Vector3.UP * (0.78 * point.y * edge * corner)


func _rosette(point: Vector3) -> Vector3:
	var fold := 1.0 + 0.09 * cos(12.0 * atan2(point.x, point.z))
	return Vector3(point.x * fold, point.z * fold, -point.y)
