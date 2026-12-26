# Court and everyday headwear with shaped cloth, lacing, braids and filigree.
extends "res://tools/wearable.gd"

const ROUND := 48
const RED := "#bb1728"
const CORAL := "#fb4645"
const BRONZE := "#ae6120"
const BRASS := "#ecad39"
const SHINE := "#ffdb7f"
const LACQUER := "#141725"
const SLATE := "#393c51"
const SILVER := "#d8e1eb"
const BLUE := "#194090"
const BAMBOO := "#bc8e58"
const STRAW := "#f6dc9e"
const MESH := 0.014
const NON_RADIUS := 2.284
const PLATE_STEPS := 36


func _node_names(_item: String) -> Dictionary:
	return {INK: "Body", FINE: "Trim", BARE: "Bare", MESH: "Silk"}


func _add_mesh(root: Node3D, part: String, mesh: Mesh, ink: float) -> void:
	super(root, part, mesh, ink)
	if ink == MESH:
		_make_see_through(root.get_node(part), false, true)


func _necklace(at: Transform3D, side: float) -> void:
	var path := []
	for i in 16:
		var t := i / 15.0
		var x := side * (2.454 + 0.078 * sin(PI * t))
		var bead := Vector3(x, -0.028 - 1.174 * sin(PI * t), -0.591 + 1.301 * t)
		path.append(bead)
		if i % 3 == 0:
			continue
		var ink := "#be6d19" if i % 2 else "#382a1d"
		_solid(ink, at, BARE).blob(bead, Vector3.ONE * 0.074, 8, 4)
	_solid(LACQUER, at, BARE).pipe(path, 0.023, 4)


func _gat() -> void:
	var at := _on_top(1.105, -0.052, -0.044, 0.0)
	_solid(LACQUER, at).lathe([
		[0.0, -0.081], [1.163, -0.081], [1.207, 0.022], [1.198, 0.235],
		[1.181, 0.27], [1.149, 0.308],
	], ROUND)
	_solid("#161525c4", at, MESH).lathe([
		[2.62, 0.028], [1.767, 0.016], [1.194, 0.057], [1.168, 0.322],
		[0.957, 1.382], [0.903, 1.487], [0.821, 1.49], [0.0, 1.495],
	], ROUND)
	var edge := _solid(LACQUER, at, FINE)
	edge.lathe([[2.591, -0.007], [2.633, 0.0], [2.633, 0.06], [2.596, 0.062]], ROUND)
	edge.lathe([[0.957, 1.372], [0.983, 1.394], [0.919, 1.51], [0.831, 1.515]], ROUND)
	var silk := _solid(SLATE, at, BARE)
	silk.lathe([[1.214, 0.117], [1.212, 0.156]], ROUND)
	silk.lathe([[1.184, 0.273], [1.166, 0.337]], ROUND)
	var rib := _solid("#242531", at, BARE)
	for i in 24:
		var ray := _level(TAU * i / 24)
		rib.tube([ray * 1.193 + Vector3.UP * 0.05, ray * 2.62 + Vector3.UP * 0.025],
				[0.012, 0.008], 4)
	for side: float in SIDES:
		_necklace(at, side)


func _non_la() -> void:
	var at := _on_top(1.583, -0.137, -0.048, 0.0, 0.075)
	_solid(BAMBOO, at).lathe([
		[0.0, -0.017], [1.339, -0.017], [1.38, 0.012], [1.34, 0.606],
		[1.407, 0.589], [2.23, 0.004], [NON_RADIUS, 0.0], [NON_RADIUS, 0.082],
		[2.241, 0.096], [2.211, 0.036],
	], ROUND)
	_solid(STRAW, at, BARE).lathe([
		[NON_RADIUS, 0.081], [2.224, 0.123], [0.194, 1.549], [0.059, 1.629], [0.0, 1.632],
	], ROUND)
	var weave := _solid("#ebc784", at, BARE)
	for i in 16:
		var r := (i + 1) * 0.132
		var y := 1.693 - r * 0.7024
		weave.lathe([[r + 0.019, y - 0.011], [r, y + 0.009], [r - 0.012, y + 0.012]], ROUND)
	for i in 24:
		var ray := _level(TAU * i / 24)
		weave.tube([ray * 2.266 + Vector3.UP * 0.094, ray * 0.171 + Vector3.UP * 1.565],
				[0.016, 0.007], 4)
	var edge := _solid("#896434", at, BARE)
	edge.lathe([[2.285, 0.012], [2.304, 0.041], [2.277, 0.076]], ROUND)
	for side: float in SIDES:
		_ribbon(at, side)


func _ribbon(at: Transform3D, side: float) -> void:
	var loop := at.rotated_local(Vector3.UP, PI / 2)
	var silk := _solid("#933565", loop, FINE)
	var tie := Vector3(0.267, 0.141, side * 2.045)
	silk.tube([
		tie, Vector3(0.281, -0.232, side * 2.282), Vector3(0.138, -0.847, side * 2.356),
		Vector3(-0.15, -1.134, side * 2.354), Vector3(-0.407, -0.823, side * 2.332),
		Vector3(-0.467, -0.206, side * 2.267), Vector3(-0.532, 0.123, side * 1.98),
	], [0.1, 0.09, 0.09, 0.083, 0.09, 0.09, 0.1], 6, 0.62)
	var knot := Vector3(0.28, -0.059, side * 2.18)
	_solid("#c9578e", loop, BARE).blob(knot, Vector3(0.12, 0.102, 0.13))


func _qing_hat() -> void:
	var at := _on_top(1.473, -0.031, 0.032, 0.0)
	_solid(BAMBOO, at).lathe([
		[0.0, -0.057], [1.496, -0.057], [2.024, 0.013],
		[2.064, 0.057], [2.044, 0.154], [1.939, 0.213],
	], ROUND)
	_solid(STRAW, at, BARE).lathe([[2.021, 0.168], [0.455, 1.216], [0.0, 1.342]], ROUND)
	_solid("#cfc180", at, FINE).lathe([[2.036, 0.031], [2.078, 0.079], [2.03, 0.155]], ROUND)
	_solid(RED, at, BARE).lathe([
		[1.812, 0.322], [1.823, 0.377], [1.208, 0.818], [0.725, 1.169],
		[0.479, 1.315], [0.332, 1.361], [0.0, 1.413],
	], ROUND)
	for i in 84:
		_fringe(at, i)
	_solid(BRASS, at, FINE).lathe([
		[0.388, 1.255], [0.38, 1.398], [0.219, 1.469], [0.179, 1.582],
		[0.231, 1.63], [0.228, 1.694], [0.0, 1.718],
	], 20)
	_solid("#ae1425", at, FINE).blob(Vector3.UP * 1.861, Vector3.ONE * 0.248, 16, 9)
	_solid("#ffe8c8", at, BARE).blob(Vector3(0.083, 1.977, -0.197), Vector3.ONE * 0.048, 8, 4)
	_plume(at)


func _fringe(at: Transform3D, i: int) -> void:
	var strand := _level(TAU * i / 84)
	var r := 1.812 + 0.068 * sin(i * 1.11) + 0.034 * cos(i * 2.419)
	var colour: String = [RED, "#d7292d", "#881020", RED, CORAL][i % 5]
	_solid(colour, at, BARE).tube([
		strand * r + Vector3.UP * (1.585 - r * 0.671),
		strand * 1.407 + Vector3.UP * 0.679,
		strand * 0.86 + Vector3.UP * 1.076,
		strand * 0.354 + Vector3.UP * 1.333,
	], [0.055, 0.054, 0.04, 0.018], 5)


func _plume(at: Transform3D) -> void:
	var stem := Vector3(0.0, 1.485, 0.079)
	var axis := Vector3(-0.736, -0.093, 0.663).normalized()
	var quill := at * Transform3D(_frame(axis, Vector3.DOWN), stem)
	_solid("#a1cebc", quill, FINE).lathe([
		[0.103, 0.0], [0.131, 0.08], [0.092, 0.792], [0.055, 0.853],
	], 10)
	_solid(BRASS, quill, BARE).lathe([[0.103, 0.624], [0.105, 0.718]], 12)
	_solid("#24584e", quill, FINE).blob(Vector3.UP * 2.039,
			Vector3(0.206, 1.255, 0.115), 10, 10)
	var turn := quill.rotated_local(Vector3.UP, -0.75)
	var eye := turn.translated_local(Vector3.UP * 2.939)
	_solid("#6b9156", eye, BARE).blob(Vector3.ZERO, Vector3(0.283, 0.419, 0.139))
	_solid(BRASS, eye, BARE).blob(Vector3.BACK * 0.049, Vector3(0.195, 0.261, 0.134))
	_solid("#1ca7ac", eye, BARE).blob(Vector3.BACK * 0.106, Vector3(0.151, 0.181, 0.1))
	_solid("#1d3178", eye, BARE).blob(Vector3.BACK * 0.169, Vector3(0.103, 0.127, 0.069))


func _mongol_hat() -> void:
	var at := _on_top(1.328, -0.093, 0.046, 0.0, -0.045)
	_solid(BLUE, at).lathe([
		[0.0, -0.092], [1.33, -0.092], [1.478, 0.37], [1.381, 0.762], [0.746, 1.281],
		[0.324, 1.579], [0.183, 1.752], [0.0, 1.769],
	], ROUND)
	var seam := _solid(BRASS, at, BARE)
	for i in 32:
		var ray := _level(TAU * i / 32)
		seam.tube([ray * 1.395 + Vector3.UP * 0.76, ray * 0.748 + Vector3.UP * 1.285,
				ray * 0.326 + Vector3.UP * 1.588, ray * 0.184 + Vector3.UP * 1.711],
				[0.024, 0.017, 0.015, 0.013], 4)
	_velvet(at)
	_solid(BRASS, at, FINE).lathe([
		[0.385, 1.55], [0.318, 1.66], [0.201, 1.742], [0.223, 1.848], [0.0, 1.852],
	], 20)
	_solid(RED, at, FINE).blob(Vector3.UP * 2.007, Vector3.ONE * 0.26, 12, 7)
	for side: float in SIDES:
		var loop := _solid(RED, at, FINE)
		var x := 0.246 * side
		loop.tube([Vector3(0.0, 1.829, 0.0), Vector3(x, 1.386, 0.785),
				Vector3(x * 1.443, 0.819, 1.402), Vector3(x * 2.057, 0.358, 1.828),
				Vector3(x * 2.664, -0.69, 2.351)], [0.066, 0.172, 0.201, 0.216, 0.189],
				8, 0.22)


func _velvet(at: Transform3D) -> void:
	var velvet := _solid("#362320", at)
	velvet.lathe([
		[1.283, -0.086], [1.44, -0.097], [1.601, 0.014], [1.737, 0.422],
		[1.714, 0.686], [1.646, 0.758], [1.496, 0.756], [1.35, 0.63],
	], ROUND)
	var stripe := _solid("#664231", at, BARE)
	stripe.lathe([[1.733, 0.335], [1.757, 0.479], [1.724, 0.621]], ROUND)
	var braid := _solid(BRASS, at, BARE)
	braid.lathe([[1.699, 0.652], [1.707, 0.715], [1.661, 0.766], [1.588, 0.771]], ROUND)
	for solid: Solid in [velvet, stripe, braid]:
		for i in solid.points.size():
			var p := solid.points[i]
			var lift := 0.253 * cos(2.0 * atan2(p.x, p.z))
			solid.points[i].y += lift * smoothstep(0.0, 0.7, p.y)


func _kabuto() -> void:
	var at := _on_top(1.587, -0.069, 0.052, 0.0)
	_solid(LACQUER, at).lathe([
		[0.0, -0.044], [1.484, -0.044], [1.616, 0.092], [1.593, 0.332],
		[1.468, 0.652], [1.237, 0.962], [0.887, 1.235], [0.477, 1.396], [0.0, 1.43],
	], ROUND)
	var rib := _solid(SLATE, at, BARE)
	for i in 16:
		var out := _level(TAU * i / 16)
		rib.tube([
			out * 1.599 + Vector3.UP * 0.36, out * 1.479 + Vector3.UP * 0.661,
			out * 1.246 + Vector3.UP * 0.976, out * 0.899 + Vector3.UP * 1.249,
			out * 0.492 + Vector3.UP * 1.406, out * 0.285 + Vector3.UP * 1.442,
		], [0.035, 0.043, 0.04, 0.031, 0.027, 0.025], 5)
	_solid(BRASS, at, FINE).lathe([
		[0.421, 1.381], [0.421, 1.438], [0.257, 1.502], [0.174, 1.561], [0.116, 1.57],
		[0.122, 1.417],
	], 18)
	_solid(BRASS, at, BARE).lathe([[1.615, 0.227], [1.605, 0.283]], ROUND)
	_plate(_solid(LACQUER, at, FINE), -0.932, 0.932, [
		[1.456, 0.181], [2.03, -0.024], [2.075, 0.024], [2.049, 0.107], [1.562, 0.314],
	])
	for i in 4:
		_shikoro(at, i)
	for side: float in SIDES:
		_flap(_facing_out(at, 2.322, 0.122, side * 0.939).rotated_local(Vector3.UP, side * 0.75))
	_crescent(at.translated_local(Vector3(0.0, 0.453, -1.661)))


func _plate(solid: Solid, start: float, end: float, profile: Array) -> void:
	var n := profile.size()
	if n > 2:
		_end_plate(solid, start, profile, -1)
		_end_plate(solid, end, profile, 1)
	for j in (n if n > 2 else 1):
		_surface(solid, start, end, profile[j], profile[(j + 1) % n])


func _end_plate(solid: Solid, angle: float, profile: Array, side: int) -> void:
	var aim := _level(angle + side * PI / 2)
	var base := solid.points.size()
	for row: Array in profile:
		solid.at(_level(angle) * row[0] + Vector3.UP * row[1], aim)
	for j in range(1, profile.size() - 1):
		solid.tri(base, base + j, base + j + 1, aim)


func _surface(solid: Solid, start: float, end: float, low: Array, high: Array) -> void:
	for i in PLATE_STEPS + 1:
		var angle := lerpf(start, end, float(i) / PLATE_STEPS)
		var ray := _level(angle)
		var a := solid.at(ray * low[0] + Vector3.UP * low[1])
		solid.at(ray * high[0] + Vector3.UP * high[1])
		if i > 0:
			var out: Vector3 = ray * (high[1] - low[1]) + Vector3.UP * (low[0] - high[0])
			solid.quad(a - 2, a - 1, a + 1, a, out)


func _shikoro(at: Transform3D, tier: int) -> void:
	var r := 2.251 + tier * 0.143
	var y := 0.104 - tier * 0.296
	var a := 0.959 + 0.074 * tier
	var strip := at.translated_local(Vector3.UP * y)
	var top := 1.483 if tier == 0 else r - 0.245
	_plate(_solid(LACQUER, strip, FINE), a, TAU - a, [
		[r - 0.11, -0.277], [r, -0.281], [r + 0.033, -0.194],
		[r - 0.153, 0.116], [top, 0.147],
	])
	_plate(_solid(RED if tier == 3 else BLUE, strip, BARE), a, TAU - a, [
		[r + 0.036, -0.188], [r - 0.032, -0.077],
	])
	var lace := _solid("#6388ca" if tier < 3 else CORAL, strip, BARE)
	for i in 34:
		var angle := lerpf(a + 0.05, TAU - a - 0.05, i / 33.0)
		var out := _level(angle)
		lace.tube([out * (r + 0.036) + Vector3.DOWN * 0.195,
				out * (r - 0.077) + Vector3.UP * 0.006], [0.038, 0.028], 4)


func _flap(at: Transform3D) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.31)
	_solid(BRASS, at, FINE).box(Vector3.ZERO, Vector3(0.897, 0.628, 0.133), tilt)
	_solid(LACQUER, at, BARE).box(Vector3.FORWARD * 0.062, Vector3(0.799, 0.552, 0.093), tilt)
	for i in 6:
		var axis := Basis(Vector3.BACK, TAU * i / 6)
		var pos := axis * Vector3(0.0, 0.124, -0.147)
		_solid(BRASS, at, BARE).blob(tilt * pos, Vector3(0.057, 0.091, 0.042),
				6, 3, tilt * axis)


func _crescent(at: Transform3D) -> void:
	_solid(BRONZE, at, FINE).box(Vector3(0.0, 0.172, 0.094), Vector3(0.272, 0.631, 0.305))
	for side: float in SIDES:
		var strip := _solid(BRASS, at, FINE)
		var edge := _solid(SHINE, at, BARE)
		for i in 21:
			_horn(strip, edge, side, i)


func _horn(strip: Solid, edge: Solid, side: float, i: int) -> void:
	var t := i / 20.0
	var turn := t * 1.26
	var point := Vector3(side * 2.201 * sin(turn), 0.197 + 1.978 * (1.0 - cos(turn)), 0.0)
	var mid := point + Vector3.FORWARD * 0.132
	var across := Vector3(side * sin(turn), -cos(turn), 0.0) * (0.24 - 0.233 * t)
	var a := strip.at(point + across)
	strip.at(mid)
	strip.at(point - across)
	strip.at(point + across, Vector3.BACK)
	strip.at(point - across, Vector3.BACK)
	var b := edge.at(point - across + Vector3.FORWARD * 0.019)
	edge.at(mid + Vector3.FORWARD * 0.012)
	if i == 0:
		return
	strip.quad(a - 5, a, a + 1, a - 4, Vector3.FORWARD)
	strip.quad(a - 4, a + 1, a + 2, a - 3, Vector3.FORWARD)
	strip.quad(a - 2, a - 1, a + 4, a + 3, Vector3.BACK)
	edge.quad(b - 2, b, b + 1, b - 1, Vector3.FORWARD)


func _charro_sombrero() -> void:
	var at := _on_top(1.145, -0.054, 0.041, 0.0, -0.055)
	_solid(LACQUER, at).lathe([
		[0.0, 0.0], [1.239, 0.0], [2.081, -0.051], [2.371, 0.035], [2.551, 0.26],
		[2.599, 0.494], [2.571, 0.619], [2.508, 0.618], [2.458, 0.416],
		[2.317, 0.196], [2.095, 0.102], [1.277, 0.115], [1.18, 0.186],
		[1.071, 0.63], [0.886, 1.451], [0.787, 1.692], [0.638, 1.784], [0.534, 1.781],
		[0.338, 1.666], [0.171, 1.644], [0.0, 1.633],
	], ROUND)
	var border := _solid(SILVER, at, BARE)
	border.lathe([[2.6, 0.481], [2.589, 0.619], [2.498, 0.629], [2.476, 0.488]], ROUND)
	border.lathe([[2.358, 0.024], [2.402, 0.056], [2.429, 0.111]], ROUND)
	border.lathe([[1.187, 0.182], [1.171, 0.262]], ROUND)
	border.lathe([[1.097, 0.535], [1.067, 0.657]], ROUND)
	for i in 32:
		var angle := TAU * i / 32
		_braid(_facing_out(at, 2.541, 0.294, angle).rotated_local(Vector3.RIGHT, -0.442))
	for i in 14:
		var angle := TAU * i / 14
		_braid(_facing_out(at, 1.143, 0.395, angle).rotated_local(Vector3.RIGHT, 0.236))
	var knot := _facing_out(at, 1.184, 0.389, 0.875)
	for side: float in SIDES:
		var bow := _solid(SILVER, knot, FINE)
		bow.blob(Vector3(side * 0.189, 0.0, -0.021), Vector3(0.181, 0.165, 0.106))
	_solid(SLATE, knot, FINE).box(Vector3.FORWARD * 0.074, Vector3(0.159, 0.226, 0.177))


func _braid(at: Transform3D) -> void:
	var braid := _solid(SILVER, at, BARE)
	for side: float in SIDES:
		braid.tube([Vector3(-0.248, 0.012 * side, 0.0), Vector3(0.0, 0.126 * side, 0.0),
				Vector3(0.248, 0.012 * side, 0.0)], [0.022, 0.028, 0.022], 4)
	braid.blob(Vector3.ZERO, Vector3(0.068, 0.048, 0.038), 6, 3)


func _ethiopian_crown() -> void:
	var at := _on_top(1.382, -0.129, 0.026, 0.0)
	_solid("#304839", at).lathe([
		[0.0, -0.038], [1.324, -0.038], [1.355, 0.111], [1.355, 2.032], [1.21, 2.16],
	], ROUND)
	for i in 3:
		_filigree(at.translated_local(Vector3.UP * i * 0.705), i)
	_solid(BRASS, at, FINE).lathe([
		[1.33, 1.988], [1.349, 2.113], [1.278, 2.259], [1.093, 2.397],
		[0.612, 2.611], [0.225, 2.719], [0.0, 2.733],
	], ROUND)
	for i in 12:
		var angle := TAU * i / 12
		var arc := _solid(SHINE, at, BARE)
		var ray := _level(angle)
		arc.tube([
			ray * 1.296 + Vector3.UP * 2.244, ray * 1.096 + Vector3.UP * 2.409,
			ray * 0.63 + Vector3.UP * 2.609, Vector3.UP * 2.734,
		], [0.035, 0.04, 0.027, 0.022], 5)
		_bead(_facing_out(at, 1.105, 2.36, angle + PI / 12), false)


func _filigree(at: Transform3D, tier: int) -> void:
	var rail := _solid(BRASS, at, BARE)
	rail.lathe([
		[1.309, -0.008], [1.438, -0.01], [1.474, 0.023], [1.463, 0.088],
		[1.435, 0.113], [1.31, 0.128],
	], ROUND)
	_solid(SHINE, at, BARE).lathe([[1.477, 0.026], [1.476, 0.065]], ROUND)
	for i in 12:
		var panel := _facing_out(at, 1.398, 0.387, i * TAU / 12)
		_arch(panel, tier)
		if tier == 0:
			_bead(panel, true)
	for i in 24:
		var out := _level(TAU * i / 24)
		rail.blob(out * 1.423 + Vector3.UP * 0.659, Vector3.ONE * 0.047, 6, 3)


func _arch(at: Transform3D, tier: int) -> void:
	var mould := _solid(BRASS, at, BARE)
	var wire := _solid(SHINE, at, BARE)
	mould.box(Vector3(-0.362, -0.041, 0.047), Vector3(0.062, 0.517, 0.061))
	for side: float in SIDES:
		var swell := 0.051 if tier == 0 else -0.035
		mould.tube([
			Vector3(side * 0.354, 0.131, 0.021), Vector3(side * 0.249, 0.124, 0.0),
			Vector3(side * 0.153, 0.218 + swell, -0.03), Vector3(0.0, 0.318, -0.017),
		], [0.042, 0.042, 0.045, 0.038], 4)
		wire.tube([
			Vector3(0.0, -0.192, -0.048), Vector3(side * 0.188, -0.233, -0.046),
			Vector3(side * 0.277, -0.101, -0.034), Vector3(side * 0.237, 0.018, -0.043),
			Vector3(side * 0.173, -0.024, -0.041),
		], [0.038, 0.025, 0.031, 0.034, 0.027], 4)
	mould.blob(Vector3.FORWARD * 0.044, Vector3(0.116, 0.185, 0.065), 8, 4)
	wire.box(Vector3.FORWARD * 0.109, Vector3(0.041, 0.265, 0.023))
	wire.box(Vector3(0.0, 0.04, -0.109), Vector3(0.17, 0.038, 0.033))


func _bead(at: Transform3D, hanging: bool) -> void:
	var pos := Vector3(0.0, -0.447, -0.055) if hanging else Vector3.ZERO
	var setting := _solid(BRONZE, at, BARE)
	setting.blob(pos, Vector3.ONE * 0.119, 8, 4)
	var offset := Vector3.FORWARD * 0.073 + Vector3.UP * (-0.052 if hanging else 0.049)
	_solid("#1a6044", at, BARE).blob(pos + offset, Vector3.ONE * 0.085, 8, 4)
