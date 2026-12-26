# Curved lenses, straps and fittings for eyewear and headphones.
extends "res://tools/wearable.gd"

const ROUND := 32
const CLEAR := 0.01
const EYE := Vector2(0.9, EYE_HEIGHT)
const GRAPHITE := "#161820"
const STEEL := "#788292"
const BRASS := "#db9a39"
const GILT := "#ffdf89"
const FOAM := "#2b2322"
const SADDLE := "#94512f"
const STITCH := "#edc487"
const RIM := 0.26
const STRAP_GROW := 0.128
const SHADES := [
	[-0.72, 0.55], [-0.51, 0.586], [-0.24, 0.604], [0.04, 0.61], [0.31, 0.62],
	[0.63, 0.62], [0.80, 0.59], [0.79, 0.26], [0.74, 0.21], [0.70, -0.09],
	[0.64, -0.39], [0.55, -0.51], [0.39, -0.58], [0.07, -0.61], [-0.24, -0.6],
	[-0.46, -0.544], [-0.59, -0.394], [-0.66, -0.13], [-0.74, 0.16], [-0.75, 0.46],
]
const PILOT := [
	[-0.72, 0.32], [-0.62, 0.48], [-0.46, 0.57], [-0.2, 0.635], [0.08, 0.66],
	[0.29, 0.635], [0.49, 0.561], [0.64, 0.42], [0.74, 0.22], [0.75, -0.04],
	[0.69, -0.338], [0.58, -0.535], [0.438, -0.65], [0.22, -0.694], [0.002, -0.64],
	[-0.23, -0.529], [-0.43, -0.39], [-0.61, -0.204], [-0.72, -0.015], [-0.745, 0.15],
]


func _node_names(_item: String) -> Dictionary:
	return {INK: "Body", FINE: "Trim", BARE: "Bare", CLEAR: "Glass"}


func _add_mesh(root: Node3D, part: String, mesh: Mesh, ink: float) -> void:
	super(root, part, mesh, ink)
	if ink == CLEAR:
		_make_see_through(root.get_node(part), true, false)


func _face(p: Vector2, lift: float) -> Vector3:
	var from := Vector3(p.x, p.y, -FAR)
	var hit := _skin.intersect_ray(from, Vector3.BACK)
	var place: Vector3 = hit["position"]
	return place + Vector3.FORWARD * lift


func _outline(cut: Array, side: float) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for p: Array in cut:
		shape.append(Vector2(side * p[0], p[1]))
	if side < 0.0:
		shape.reverse()
	return shape


func _oval(size: Vector2) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for i in ROUND:
		var a := TAU * i / ROUND
		shape.append(Vector2(sin(a), cos(a)) * size)
	return shape


# A clockwise outline follows a bevel profile, each step giving its scale and lift.
func _rim(solid: Solid, centre: Vector2, shape: PackedVector2Array, bevel: Array) -> void:
	var size := shape.size()
	for j in bevel.size():
		var base := solid.points.size()
		for p in shape:
			solid.at(_face(centre + p * bevel[j][0], bevel[j][1]))
		if j == 0:
			continue
		for i in size:
			var a := base + i
			var b := base + (i + 1) % size
			solid.quad(a - size, a, b, b - size, Vector3.ZERO)


func _bridge(colour: String, y: float, arch: float, radius: float, lift: float) -> void:
	var path := []
	for i in 9:
		var t := (i - 4) * 0.25
		path.append(_face(Vector2(0.32 * t, y + arch * (1.0 - t * t)), lift))
	_skin_solid(colour, FINE).pipe(path, radius)


func _temple(side: float, colour: String, r: float) -> void:
	var path := [_face(Vector2(side * 1.555, 0.179), RIM)]
	var radii := [r * 1.15]
	for i in 12:
		var angle := 0.94 + 0.081 * i
		var rise := 0.18 - 0.26 * smoothstep(1.5, 1.85, angle)
		path.append(_at(rise, side * angle, 0.103))
		radii.append(r * lerpf(1.0, 0.49, i / 11.0))
	_skin_solid(colour, FINE).tube(path, radii)


func _glare(at: Vector2, lift: float, size: Vector2, colour: String) -> void:
	var strip := _skin_solid(colour)
	for i in 9:
		var t := i * 0.125 - 0.5
		var p := at + Vector2(t * size.y * 0.61, -t * size.y)
		var half := Vector2(size.x, 0.0) * 0.5
		var a := strip.at(_face(p - half, lift))
		strip.at(_face(p + half, lift))
		if i > 0:
			strip.quad(a - 2, a - 1, a + 1, a, Vector3.FORWARD)


func _sunglasses() -> void:
	for side: float in SIDES:
		var centre := Vector2(EYE.x * side, EYE.y)
		var shape := _outline(SHADES, side)
		_rim(_skin_solid("#101018", FINE), centre, shape, [
			[0.76, 0.12], [0.986, 0.12], [1.05, 0.237], [1.04, 0.313],
			[0.995, 0.349], [0.86, 0.344], [0.81, 0.3], [0.81, 0.12],
		])
		_rim(_skin_solid("#222637"), centre, shape, [
			[0.84, 0.295], [0.6, 0.321], [0.3, 0.331], [0.0, 0.335],
		])
		_glare(centre + Vector2(0.163, 0.144), 0.362, Vector2(0.149, 0.556), "#b8d7ee")
		_glare(centre + Vector2(0.001, 0.144), 0.362, Vector2(0.052, 0.556), "#f4fdff")
		_temple(side, GRAPHITE, 0.098)
		var pin := _face(Vector2(side * 1.617, 0.26), 0.356)
		_skin_solid("#d9e3ec").blob(pin, Vector3(0.063, 0.035, 0.044), 8, 4)
	_bridge(GRAPHITE, 0.106, 0.062, 0.109, RIM)


func _aviators() -> void:
	for side: float in SIDES:
		var centre := Vector2(EYE.x * side, EYE.y)
		var shape := _outline(PILOT, side)
		_rim(_skin_solid(BRASS, FINE), centre, shape, [
			[0.895, 0.14], [1.031, 0.14], [1.04, 0.284], [0.994, 0.32],
			[0.927, 0.325], [0.892, 0.298], [0.892, 0.14],
		])
		_rim(_skin_solid(GILT), centre, shape, [[1.005, 0.314], [0.961, 0.33], [0.935, 0.328]])
		_rim(_skin_solid("#15485a"), centre, shape, [
			[0.915, 0.27], [0.66, 0.297], [0.33, 0.31], [0.0, 0.321],
		])
		_glare(centre + Vector2(0.185, 0.138), 0.341, Vector2(0.208, 0.673), "#72c4d6")
		_glare(centre + Vector2(0.006, 0.158), 0.344, Vector2(0.065, 0.74), "#ffe6ba")
		_temple(side, GILT, 0.053)
		var pin := _face(Vector2(side * 1.525, 0.142), 0.281)
		_skin_solid(GILT).blob(pin, Vector3(0.08, 0.07, 0.085), 8, 4)
	_bridge(GILT, 0.258, 0.012, 0.039, 0.282)
	_bridge(BRASS, -0.078, 0.129, 0.048, 0.247)


func _eyepatch() -> void:
	var patch := _outline(PILOT, 1.0)
	_rim(_skin_solid(GRAPHITE, FINE), EYE, patch, [
		[0.78, 0.05], [1.065, 0.068], [1.08, 0.151], [1.023, 0.226], [0.916, 0.249],
		[0.818, 0.228], [0.613, 0.293], [0.36, 0.343], [0.0, 0.356],
	])
	_rim(_skin_solid("#393446"), EYE, patch, [[1.01, 0.237], [0.96, 0.255], [0.925, 0.251]])
	for i in patch.size():
		var a := _face(EYE + patch[i] * 0.926, 0.261)
		var b := _face(EYE + patch[i - 1].lerp(patch[i], 0.458) * 0.926, 0.261)
		_skin_solid(STEEL).pipe([a, b], 0.015, 4)
	var belt := []
	for i in 65:
		var a := lerpf(-0.21, TAU - 0.75, i / 64.0)
		var y := 0.118 + 0.553 * smoothstep(-0.3, 0.23, a)
		y -= 0.553 * smoothstep(0.65, 2.67, a)
		belt.append(_at(y, -a, 0.144))
	_skin_solid(GRAPHITE, FINE).pipe(belt, 0.079)
	for p: Vector2 in [Vector2(0.4, 0.183), Vector2(1.531, 0.088)]:
		_skin_solid(BRASS).blob(_face(p, 0.249), Vector3.ONE * 0.055, 8, 4)


func _strap(colour: String, start: float, y: float, width: float, lift: float) -> void:
	var strips := []
	for edge: Array in [[-1.0, -0.104], [-0.92, 0.0], [0.92, 0.0], [1.0, -0.104]]:
		var row := PackedVector3Array()
		for i in 57:
			var a := lerpf(start, TAU - start, i / 56.0)
			row.append(_at(y + width * edge[0], a, lift + edge[1]))
		strips.append(row)
	_skin_solid(colour).grid(strips, Vector3.DOWN * 2.0, Vector3.UP * 2.0, false)


func _flight_goggles() -> void:
	_strap(FOAM, 0.727, EYE.y, 0.202, STRAP_GROW)
	_strap(SADDLE, 0.74, EYE.y, 0.156, STRAP_GROW + 0.035)
	for side: float in SIDES:
		_loupe(side)
		var pin := _at(EYE.y, side * 1.225, STRAP_GROW + 0.055)
		var turn := Basis(Vector3.UP, -side * 1.225)
		_skin_solid(BRASS, FINE).box(pin, Vector3(0.132, 0.465, 0.111), turn)
		_skin_solid(STITCH).blob(pin + turn * Vector3.FORWARD * 0.07, Vector3.ONE * 0.055, 8, 4)
	_bridge(FOAM, EYE.y, 0.105, 0.143, 0.216)
	_bridge(BRASS, EYE.y, 0.099, 0.07, 0.32)


func _loupe(side: float) -> void:
	var centre := Vector2(EYE.x * side, EYE.y)
	var shape := _oval(Vector2(0.841, 0.733))
	_rim(_skin_solid(FOAM, FINE), centre, shape, [
		[0.7, 0.0], [1.0, 0.02], [1.05, 0.156], [0.967, 0.279],
		[0.73, 0.281], [0.675, 0.125], [0.7, 0.0],
	])
	_rim(_skin_solid(SADDLE), centre, shape, [[1.05, 0.163], [0.966, 0.29], [0.806, 0.321]])
	for i in range(0, shape.size(), 2):
		var a := _face(centre + shape[i] * 0.938, 0.31)
		var b := _face(centre + shape[i + 1] * 0.938, 0.31)
		_skin_solid(STITCH).pipe([a, b], 0.014, 5)
	_rim(_skin_solid(BRASS, FINE), centre, shape, [
		[0.86, RIM], [0.862, 0.353], [0.81, 0.436], [0.715, 0.427],
		[0.682, 0.367], [0.683, 0.212],
	])
	_rim(_skin_solid(GILT), centre, shape, [[0.823, 0.427], [0.764, 0.448], [0.714, 0.441]])
	_rim(_skin_solid("#ff962b76", CLEAR), centre, shape, [
		[0.702, 0.372], [0.48, 0.406], [0.244, 0.418], [0.0, 0.423],
	])
	_glare(centre + Vector2(0.179, 0.163), 0.43, Vector2(0.093, 0.426), "#fff5ca")
	_glare(centre + Vector2(0.018, 0.277), 0.43, Vector2(0.055, 0.278), "#ffffff")


func _headphones() -> void:
	_cushions("#df473a", "#fb9960", GRAPHITE)


func _headset() -> void:
	_cushions("#43503c", "#bcb579", "#36382e")
	var boom := []
	for i in 16:
		var t := i / 15.0
		var h := lerpf(-0.17, -1.025, smoothstep(0.03, 0.914, t))
		boom.append(_at(h, lerpf(1.45, 0.21, t), 0.53))
	_skin_solid(STEEL, FINE).pipe(boom, 0.045)
	_skin_solid(GRAPHITE, FINE).blob(boom[-1], Vector3(0.24, 0.139, 0.147), 12, 6)
	_skin_solid("#ffb543").blob(boom[-1] + Vector3.FORWARD * 0.145, Vector3.ONE * 0.033, 8, 4)


func _cushions(shell: String, edge: String, band: String) -> void:
	_headband(band, 0.214, 0.129, FINE)
	_headband(shell, 0.183, 0.246, FINE)
	_headband(edge, 0.031, 0.274, BARE)
	for side: float in SIDES:
		var at := _at(-0.086, side * PI / 2.0, -0.174)
		var cup := Transform3D(_frame(Vector3.RIGHT * side, Vector3.UP), at)
		_solid("#212029", cup, FINE).lathe([
			[0.0, 0.0], [0.552, 0.0], [0.668, 0.119], [0.703, 0.232],
			[0.657, 0.39], [0.584, 0.416], [0.0, 0.426],
		], 24)
		_solid(shell, cup, FINE).lathe([
			[0.538, 0.318], [0.631, 0.399], [0.633, 0.57], [0.573, 0.695],
			[0.471, 0.764], [0.0, 0.776],
		], 24)
		_solid(edge, cup, BARE).lathe([[0.638, 0.468], [0.638, 0.529]], 24)
		_solid(band, cup, FINE).lathe([
			[0.395, 0.693], [0.408, 0.77], [0.359, 0.808], [0.0, 0.824],
		], 24)
		_yoke(cup, edge)


func _headband(colour: String, half: float, lift: float, ink: float) -> void:
	var rows := []
	for edge: Array in [[-1.0, -0.14], [-1.0, 0.0], [1.0, 0.0], [1.0, -0.14]]:
		var ring := PackedVector3Array()
		for i in 41:
			var a := 1.368 * (i / 20.0 - 1.0)
			var axis := Vector3(sin(a), cos(a), half * edge[0] * 0.5)
			ring.append(_on(axis, lift + edge[1]))
		rows.append(ring)
	_skin_solid(colour, ink).grid(rows, Vector3.FORWARD, Vector3.BACK, false)


func _yoke(cup: Transform3D, accent: String) -> void:
	var wire := _solid(GRAPHITE, cup, FINE)
	wire.box(Vector3(0.0, 0.363, 0.805), Vector3(0.44, 0.254, 0.378))
	for side: float in SIDES:
		wire.tube([
			Vector3(0.0, 0.348, 0.853), Vector3(0.405 * side, 0.48, 0.684),
			Vector3(0.649 * side, 0.471, 0.402), Vector3(0.654 * side, 0.471, -0.036),
		], [0.072, 0.075, 0.081, 0.074])
		var swivel := Vector3(side * 0.676, 0.471, -0.036)
		_solid(accent, cup, BARE).blob(swivel, Vector3(0.083, 0.115, 0.115))
	for i in 5:
		var height := 0.441 - 0.127 * absf(i - 2)
		_solid(accent, cup, BARE).box(Vector3(0.093 * (i - 2), 0.822, 0.0),
				Vector3(0.045, 0.021, height))


func _gas_mask() -> void:
	_mask("#967652", "#55412c", "#757658", "#e4cf89")
	var tilt := Basis(Vector3.RIGHT, -PI / 2.0 - 0.21)
	var filter := Transform3D(tilt, _face(Vector2(0.0, -0.765), 0.152))
	_canister(filter, "#636648", "#a19c79", 1.0)


func _respirator() -> void:
	_mask("#363942", GRAPHITE, "#515864", "#93a6ad")
	for side: float in SIDES:
		var tilt := Basis(Vector3.RIGHT, -PI / 2.0 - 0.235)
		var turn := Basis(Vector3.UP, -0.55 * side) * tilt
		var filter := Transform3D(turn, _face(Vector2(side * 0.75, -0.803), 0.135))
		_canister(filter, "#262730", "#ffbc40", 0.761)
	var centre := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), _face(Vector2(0.0, -0.785), 0.281))
	_solid(STEEL, centre, FINE).lathe([[0.303, 0.0], [0.301, 0.146], [0.0, 0.159]], 20)
	_solid(GRAPHITE, centre, BARE).lathe([[0.251, 0.135], [0.242, 0.17], [0.0, 0.183]], 20)
	for i in 3:
		_solid(STEEL, centre, BARE).box(Vector3(0.0, 0.18, (i - 1) * 0.113),
				Vector3(0.377, 0.046, 0.048))


func _mask(cloth: String, border: String, ring: String, trim: String) -> void:
	var outline := [
		[-1.591, 0.371], [-1.432, 0.663], [-1.16, 0.831], [-0.78, 0.849],
		[-0.419, 0.758], [0.0, 0.656], [0.419, 0.758], [0.78, 0.849],
		[1.16, 0.831], [1.432, 0.663], [1.591, 0.371], [1.66, 0.01], [1.55, -0.316],
		[1.237, -0.605], [0.971, -0.721], [0.648, -0.887], [0.436, -1.023],
		[0.0, -1.075], [-0.436, -1.023], [-0.648, -0.887], [-0.971, -0.721],
		[-1.237, -0.605], [-1.55, -0.316], [-1.66, 0.01],
	]
	var shape := _outline(outline, 1.0)
	var centre := Vector2(0.0, EYE.y)
	_rim(_skin_solid(border, FINE), centre, shape, [
		[0.85, 0.02], [1.0, 0.03], [1.01, 0.137], [0.99, 0.187], [0.93, 0.2],
	])
	_rim(_skin_solid(cloth), centre, shape, [
		[0.963, 0.174], [0.944, 0.213], [0.843, 0.221], [0.695, 0.241],
		[0.566, 0.251], [0.343, 0.283], [0.0, 0.318],
	])
	for side: float in SIDES:
		_strap(border, 0.744, EYE.y + side * 0.318, 0.111, STRAP_GROW)
		_porthole(side, ring, trim)
		var stud := _face(Vector2(side * 1.411, 0.222), 0.22)
		_skin_solid(trim).blob(stud, Vector3.ONE * 0.062, 8, 4)


func _porthole(side: float, ring: String, trim: String) -> void:
	var centre := Vector2(side * 0.802, -0.09)
	var shape := _oval(Vector2.ONE * 0.578)
	_rim(_skin_solid(ring, FINE), centre, shape, [
		[1.088, 0.138], [1.136, 0.286], [1.031, 0.386], [1.013, 0.489],
		[0.948, 0.525], [0.823, 0.525], [0.743, 0.412], [0.743, RIM],
	])
	_rim(_skin_solid(trim), centre, shape, [[1.033, 0.468], [1.011, 0.502], [0.94, 0.54]])
	_rim(_skin_solid("#273739"), centre, shape, [
		[0.795, 0.42], [0.622, 0.443], [0.385, 0.464], [0.0, 0.47],
	])
	_glare(centre + Vector2(0.131, 0.083), 0.498, Vector2(0.123, 0.432), "#8fafa4")
	_glare(centre + Vector2(-0.022, 0.118), 0.5, Vector2(0.048, 0.486), "#d3dfca")


func _canister(at: Transform3D, metal: String, edge: String, size: float) -> void:
	at.basis *= size
	_solid(GRAPHITE, at, FINE).lathe([
		[0.29, -0.08], [0.356, 0.164], [0.335, 0.254], [0.265, 0.271], [0.257, 0.413],
	], 20)
	_solid(metal, at, FINE).lathe([
		[0.221, 0.286], [0.354, 0.335], [0.432, 0.405], [0.454, 0.486],
		[0.449, 0.874], [0.433, 0.906], [0.33, 0.914], [0.301, 0.878], [0.0, 0.884],
	], 24)
	for height: float in [0.489, 0.816]:
		_solid(edge, at, BARE).lathe([
			[0.445, height - 0.03], [0.478, height], [0.478, height + 0.055],
			[0.443, height + 0.077],
		], 24)
	for i in 5:
		var strip := sqrt(0.29 * 0.29 - pow((i - 2) * 0.107, 2))
		_solid(GRAPHITE, at, BARE).box(Vector3(0.0, 0.891, (i - 2) * 0.107),
				Vector3(strip * 2.0, 0.015, 0.047))
