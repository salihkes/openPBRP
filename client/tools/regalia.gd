# Laurel leaves, cockades, dress caps and vestments around the upper curve of the flag.
extends "res://tools/hat_trimmings.gd"

const FELT := "#22222c"
const MARINE := "#1e2944"
const MADDER := "#bb2435"
const GILT := "#ffd973"
const OCHRE := "#b87e2f"
const PEARL := "#fff7e6"


func _laurel_wreath() -> void:
	for side: float in SIDES:
		var branch := []
		var widths := []
		for i in 15:
			var angle := (PI - 0.197 * i) * side
			branch.append(_olive(angle, 0.118))
			widths.append(0.065 - 0.002 * i)
			_sprout(angle, side, i)
		_skin_solid(OCHRE, FINE).tube(branch, widths, 7)
	_bow(_facing_out(Transform3D.IDENTITY, 2.075, 0.501, PI), MADDER)


func _olive(angle: float, lift: float, slope := 0.0) -> Vector3:
	var height := 0.456 + 0.221 * cos(angle) + slope
	return _on(_level(angle) + Vector3.UP * height, lift)


func _sprout(angle: float, side: float, index: int) -> void:
	var base := _olive(angle, 0.11)
	for s: float in SIDES:
		var tip := _olive(angle - 0.285 * side, 0.235, 0.239 * s)
		var leaf := _skin_solid(GILT if s > 0.0 else BRASS, FINE)
		var turn := _frame(tip - base, base)
		var at := base.lerp(tip, 0.5)
		leaf.blob(at, Vector3(0.133, 0.34, 0.058), 7, 5, turn)
		var vein := _skin_solid(OCHRE)
		vein.tube([base, at + turn.z * 0.061, tip], [0.026, 0.015, 0.005], 5)
	if index % 3 == 0:
		var fruit := _skin_solid("#833546")
		fruit.blob(_olive(angle, 0.211), Vector3.ONE * 0.079, 8, 5)


func _bicorne() -> void:
	var hat := _on_top(1.237, -0.137, 0.044, 0.0, 0.048)
	_solid(FELT, hat).lathe([
		[0.0, -0.02], [1.29, -0.02], [1.36, 0.24], [1.34, 1.07], [1.17, 1.44],
		[0.84, 1.59], [0.0, 1.67],
	], ROUND)
	_shape(_solid(FELT, hat), [
		[1.07, 0.0], [1.53, -0.07], [1.78, 0.07], [1.86, 0.41], [1.88, 0.93],
		[1.887, 1.0], [1.804, 1.019], [1.735, 0.961], [1.683, 0.453], [1.24, 0.243],
	], _turn_up, 72)
	_shape(_solid("#414151", hat, BARE), [
		[1.889, 0.906], [1.904, 0.935], [1.894, 0.966],
	], _turn_up, 72)
	var ribbon := _facing_out(hat, 1.506, 1.018, 0.486).rotated_local(Vector3.UP, 0.298)
	_cockade(ribbon, 0.374)
	var lace := _solid("#454253", ribbon, FINE)
	lace.box(Vector3(0.092, -0.305, -0.158), Vector3(0.126, 0.985, 0.066),
			Basis(Vector3.BACK, 0.289))
	_jewel(ribbon.translated_local(Vector3(0.191, -0.605, -0.195)), OCHRE, Vector2(0.115, 0.115))


func _turn_up(p: Vector3) -> Vector3:
	var end := smoothstep(0.54, 1.793, absf(p.x))
	p.x *= 1.339
	p.z *= 0.77 * (1.0 - 0.43 * end)
	p.y = p.y * (1.903 - end * 1.534) - 0.04 * end - 0.18 * pow(absf(p.x) / 2.55, 5.0)
	return p


func _cockade(at: Transform3D, r: float) -> void:
	var axis := at.rotated_local(Vector3.RIGHT, -PI * 0.5)
	for i in 3:
		var colour: String = [MADDER, PEARL, "#254996"][i]
		var radius := r * (1.0 - 0.297 * i)
		var y := 0.02 + i * 0.037
		_solid(colour, axis, BARE).lathe([
			[0.0, y - 0.081], [radius, y - 0.066], [radius, y], [0.0, y],
		], 24)


func _kepi() -> void:
	var hat := _on_top(1.319, -0.092, 0.073, 0.0, -0.097)
	_peak(hat)
	_solid(MARINE, hat).lathe([
		[0.0, 0.0], [1.395, 0.0], [1.43, 0.11], [1.433, 0.584], [1.394, 0.612],
	], SMOOTH)
	_shape(_solid(MADDER, hat), [
		[1.411, 0.562], [1.47, 0.623], [1.512, 1.183], [1.451, 1.249], [1.327, 1.192],
		[1.249, 1.122], [0.0, 1.122],
	], _slouch)
	_shape(_solid(MARINE, hat, FINE), [
		[1.502, 1.148], [1.534, 1.194], [1.473, 1.25], [1.4, 1.233],
	], _slouch)
	for i in 4:
		var out := _level(TAU * i / 4)
		var seam := [_slouch(out * 1.459 + Vector3.UP * 0.607),
				_slouch(out * 1.518 + Vector3.UP * 1.195)]
		_solid(MARINE, hat, BARE).pipe(seam, 0.035, 6)
	_chin(hat, BLACK, 0.231)


func _slouch(p: Vector3) -> Vector3:
	var rise := smoothstep(0.58, 1.18, p.y)
	p.y += rise * p.z * 0.149
	p.z -= rise * 0.126
	return p


func _peak(hat: Transform3D) -> void:
	var peak := _solid(BLACK, hat)
	var centre := Vector3(0.0, 0.041, -1.083)
	peak.blob(centre, Vector3(1.464, 0.118, 1.097), 32, 7, Basis(Vector3.RIGHT, -0.092))
	var edge := _solid("#474652", hat, BARE)
	var points := []
	for i in 25:
		var a := (i - 12) * 0.116
		points.append(centre + Vector3(1.447 * sin(a), 0.05 - 0.097 * cos(a), -1.079 * cos(a)))
	edge.pipe(points, 0.026, 5)


func _chin(hat: Transform3D, colour: String, height: float) -> void:
	var rows := []
	for y: float in [-0.077, 0.077]:
		var row := PackedVector3Array()
		for i in 21:
			var a := (i - 10) * 0.139
			row.append(_level(a) * 1.46 + Vector3.UP * (height + y + 0.082 * a * a))
		rows.append(row)
	_solid(colour, hat, FINE).grid(rows, Vector3.ZERO, Vector3.UP, false)
	for side: float in SIDES:
		_jewel(_facing_out(hat, 1.468, height + 0.146, side * 1.358), GILT, Vector2(0.134, 0.134))


func _shako() -> void:
	var hat := _on_top(1.32, -0.075, 0.034)
	_peak(hat)
	_solid("#20232d", hat).lathe([
		[0.0, 0.0], [1.37, 0.0], [1.41, 0.131], [1.438, 0.599],
		[1.63, 2.086], [1.651, 2.274], [1.555, 2.362], [0.0, 2.373],
	], SMOOTH)
	var braid := _solid(BRASS, hat, FINE)
	braid.lathe([[1.6, 2.015], [1.669, 2.033], [1.683, 2.201], [1.626, 2.243]], SMOOTH)
	braid.lathe([[1.377, 0.039], [1.451, 0.06], [1.455, 0.125], [1.381, 0.143]], SMOOTH)
	_chin(hat, BRASS, 0.283)
	var plate := _facing_out(hat, 1.51, 1.112, 0.0).rotated_local(Vector3.RIGHT, -0.119)
	_cockade(_facing_out(hat, 1.666, 1.971, 0.0), 0.311)
	_solid(BRASS, plate, FINE).box(Vector3.ZERO, Vector3(0.78, 0.78, 0.129),
			Basis(Vector3.BACK, PI * 0.25))
	_jewel(plate.translated_local(Vector3.FORWARD * 0.068), MADDER, Vector2(0.269, 0.293))
	for i in 2:
		_braid(hat, 0.405 + i * 0.13)
	var tuft := _solid(MADDER, hat, FINE)
	tuft.tube([Vector3(0, 2.124, -1.515), Vector3(0, 2.593, -1.51)], [0.082, 0.117])
	tuft.blob(Vector3(0, 2.839, -1.5), Vector3(0.363, 0.446, 0.356), 12, 7)


func _braid(hat: Transform3D, drop: float) -> void:
	for side: float in SIDES:
		var cord := []
		for i in 19:
			var t := float(i) / 18
			var y := 1.951 - 0.775 * t - drop * sin(PI * t)
			cord.append(_level(t * 1.497 * side) * (1.522 + 0.112 * y) + Vector3.UP * y)
		_solid(GILT, hat, BARE).pipe(cord, 0.043, 6)


func _cross(at: Transform3D, size: float) -> void:
	var gold := _solid(BRASS, at, FINE)
	gold.box(Vector3.ZERO, Vector3(0.149, 1.03, 0.129) * size)
	gold.box(Vector3.UP * 0.112 * size, Vector3(0.688, 0.139, 0.135) * size)
	var heart := at.translated_local(Vector3(0.0, 0.112, -0.086) * size)
	_jewel(heart, "#ac2641", Vector2.ONE * size * 0.139)


func _lappets(hat: Transform3D) -> void:
	for side: float in SIDES:
		var angle := PI + side * 0.357
		_lappet(hat, angle, PEARL, 0.238, 0.0)
		_lappet(hat, angle, BRASS, 0.072, 0.027)


func _lappet(hat: Transform3D, angle: float, cloth: String, w: float, lift: float) -> void:
	var strip := _solid(cloth, hat, FINE)
	var rows := []
	for cut: Array in [[1.127, 0.43], [1.652, -0.027], [2.018, -0.796], [2.22, -1.44]]:
		var axis: Vector3 = _level(angle) * (cut[0] + lift) + Vector3.UP * cut[1]
		rows.append(PackedVector3Array([axis - Vector3.RIGHT * w, axis + Vector3.RIGHT * w]))
	strip.grid(rows, Vector3.DOWN * 3.0, Vector3.UP, false)


func _mitre() -> void:
	var hat := _on_top(1.338, -0.036, 0.025, 0.0)
	_lappets(hat)
	for side: float in SIDES:
		var at := hat.rotated_local(Vector3.UP, 0.0 if side > 0.0 else PI)
		_panel(at)
		var silk := at.translated_local(Vector3(0.0, 1.44, -1.235))
		_cross(silk.rotated_local(Vector3.RIGHT, 0.148), 1.18)
	var base := _solid("#fdf4d9", hat)
	base.lathe([[0.0, 0.0], [1.384, 0.0], [1.413, 0.53], [1.227, 0.574]], SMOOTH)
	_solid(BRASS, hat, FINE).lathe([[1.387, 0.0], [1.424, 0.019], [1.434, 0.265],
			[1.412, 0.347]], SMOOTH)
	for i in 14:
		_jewel(_facing_out(hat, 1.404, 0.162, i * TAU / 14), MADDER, Vector2(0.114, 0.125))


func _panel(at: Transform3D) -> void:
	var border := []
	var bottom := PackedVector3Array()
	var peaks := PackedVector3Array()
	for i in 33:
		var a := PI * (i - 16) / 32.0
		var p := Vector3(1.379 * sin(a), 0.179, -1.35 * cos(a))
		var h := 3.013 - 1.882 * absf(sin(a))
		var top := Vector3(p.x * 1.06, h, p.z * 0.69)
		bottom.append(p)
		peaks.append(top)
		border.append(top)
	_solid(PEARL, at).grid([bottom, peaks], Vector3.ZERO, Vector3.UP * 3.5, false)
	var inset := PackedVector3Array()
	for p in peaks:
		inset.append(Vector3(p.x, 1.113, 0.0))
	_solid("#bc3937", at, FINE).grid([peaks, inset], Vector3.ZERO, Vector3.ZERO, false)
	_solid(BRASS, at, BARE).pipe(border, 0.062, 6)
	var stripe := _solid("#a32330", at, BARE)
	stripe.box(Vector3(0.0, 1.405, -1.169), Vector3(0.46, 2.442, 0.066), Basis(Vector3.RIGHT, 0.15))


func _papal_tiara() -> void:
	var hat := _on_top(1.337, -0.01, 0.018)
	_lappets(hat)
	_solid(PEARL, hat).lathe([
		[0.0, 0.0], [1.328, 0.0], [1.412, 0.182], [1.435, 0.676], [1.354, 1.399],
		[1.193, 2.082], [1.013, 2.56], [0.763, 2.883], [0.416, 3.152], [0.0, 3.218],
	], SMOOTH)
	for tier: Array in [[1.474, 0.013], [1.452, 0.969], [1.292, 1.916]]:
		_coronet(hat.translated_local(Vector3.UP * tier[1]), tier[0])
	_solid(BRASS, hat, FINE).blob(Vector3.UP * 3.223, Vector3.ONE * 0.249)
	_cross(hat.translated_local(Vector3.UP * 3.732), 0.73)


func _coronet(at: Transform3D, r: float) -> void:
	var band := _solid(BRASS, at, FINE)
	band.lathe([[r - 0.172, 0.0], [r, 0.0], [r, 0.367], [r - 0.239, 0.367]], SMOOTH)
	var shade := _solid("#a04a29", at, BARE)
	shade.lathe([[r + 0.005, 0.071], [r + 0.005, 0.306]], SMOOTH)
	for i in 12:
		var angle := TAU * i / 12
		var stone := MADDER if i % 2 else "#278979"
		_jewel(_facing_out(at, r, 0.189, angle), stone, Vector2(0.175, 0.14))
		var point := _facing_out(at, r, 0.472, angle)
		var trefoil := _solid(GILT, point, BARE)
		for j in 3:
			var turn := Basis(Vector3.BACK, (j - 1.0) * 0.956)
			trefoil.blob(turn * Vector3.UP * 0.068, Vector3(0.071, 0.198, 0.061), 7, 4, turn)
