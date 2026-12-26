# Silk top hat and brass monocle with a linked watch chain.
extends "res://tools/wearable.gd"

const ROUND := 40
const FELT := "#222432"
const WELT := "#41465a"
const SATIN := "#8b243a"
const BRASS := "#f5ba43"
const LIGHT := "#fff1aa"
const DARK := "#80421f"
const LINKS := 10
const LENS := "Lens"


func _node_names(item: String) -> Dictionary:
	if item == "hat":
		return {INK: "Hat", FINE: "Band", BARE: "Details"}
	return {FINE: "RimAndChain", BARE: LENS}


func _add_mesh(root: Node3D, part: String, mesh: Mesh, ink: float) -> void:
	super(root, part, mesh, ink)
	if part == LENS:
		_make_see_through(root.get_node(part), true, true)


func _hat() -> void:
	var hat := _on_top(1.17, -0.14, 0.035, 0.0, -0.065)
	var felt := _solid(FELT, hat)
	felt.lathe([
		[0.0, 0.0], [1.13, 0.0], [1.65, 0.0], [1.84, 0.01], [1.89, 0.055],
		[1.89, 0.125], [1.84, 0.17], [1.74, 0.17], [1.32, 0.14], [1.22, 0.15],
		[1.19, 0.2], [1.15, 0.63], [1.14, 1.0], [1.17, 1.42], [1.25, 1.86],
		[1.34, 2.16], [1.36, 2.27], [1.32, 2.34], [1.23, 2.37], [0.0, 2.37],
	], ROUND)
	_curl(felt)
	var edge := _solid(WELT, hat, BARE)
	edge.lathe([[1.884, 0.09], [1.902, 0.11], [1.886, 0.15], [1.845, 0.165]], ROUND)
	_curl(edge)
	_solid(WELT, hat, BARE).lathe([[1.36, 2.27], [1.35, 2.32], [1.31, 2.345]], ROUND)
	_ribbon(hat)


func _curl(brim: Solid) -> void:
	for i in brim.points.size():
		var p := brim.points[i]
		var rise := smoothstep(1.24, 1.93, Vector2(p.x, p.z).length())
		if p.y < 0.2:
			p.y += (0.064 * p.x * p.x - 0.018 * p.z * p.z) * rise
			p.z *= 1.0 - 0.07 * rise
			brim.points[i] = p


func _ribbon(hat: Transform3D) -> void:
	_solid(SATIN, hat, FINE).lathe([
		[1.16, 0.19], [1.23, 0.2], [1.235, 0.27], [1.19, 0.63], [1.17, 0.67],
		[1.14, 0.67],
	], ROUND)
	_solid("#d35156", hat, BARE).lathe([[1.21, 0.56], [1.195, 0.63]], ROUND)
	var turn := Basis(Vector3.UP, 0.84)
	var pin := hat * Transform3D(turn, turn * Vector3(0.0, 0.42, -1.21))
	var fold := _solid("#651e34", pin, FINE)
	for side: float in SIDES:
		var tilt := Basis(Vector3.UP, 0.22 * side)
		fold.blob(Vector3(side * 0.23, 0.0, -0.016), Vector3(0.25, 0.21, 0.075), 12, 6, tilt)
	var clasp := pin * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.FORWARD * 0.08)
	_solid(BRASS, clasp, FINE).lathe([
		[0.18, -0.04], [0.18, 0.05], [0.135, 0.09], [0.0, 0.09],
	], 12)
	_solid("#5ee0d4", clasp, BARE).blob(Vector3.UP * 0.08, Vector3(0.115, 0.095, 0.115), 8, 4)


func _monocle() -> void:
	var eye := _eye(1.0)
	eye.origin.x = 0.875
	eye.origin.y = EYE_HEIGHT
	eye.origin.z -= 0.06
	_solid(DARK, eye, FINE).lathe([
		[0.635, -0.06], [0.795, -0.06], [0.795, 0.03], [0.755, 0.075],
		[0.655, 0.075], [0.635, 0.055], [0.635, -0.06],
	], ROUND)
	_solid(BRASS, eye, FINE).lathe([
		[0.797, 0.0], [0.801, 0.038], [0.764, 0.09], [0.684, 0.09], [0.657, 0.067],
	], ROUND)
	_solid(LIGHT, eye, FINE).lathe([[0.782, 0.073], [0.758, 0.1], [0.72, 0.091]], ROUND)
	_glass(eye)
	_chain(eye)


func _glass(eye: Transform3D) -> void:
	_solid("#5fcaff37", eye, BARE).lathe([[0.65, 0.0], [0.45, 0.018], [0.0, 0.03]], ROUND)
	var glint := _solid("#ffffffcd", eye, BARE)
	var arc := []
	for i in 9:
		var a := 0.45 + 0.098 * i
		arc.append(Vector3(0.541 * cos(a), 0.045, 0.541 * sin(a)))
	glint.tube(arc, [0.012, 0.026, 0.034, 0.041, 0.044, 0.041, 0.035, 0.022, 0.01], 6)
	glint.blob(Vector3(0.065, 0.045, 0.535), Vector3(0.045, 0.02, 0.04), 8, 4)


func _chain(eye: Transform3D) -> void:
	var catch := eye * Vector3(0.72, 0.0, -0.385)
	var chain := _skin_solid(BRASS, FINE)
	chain.blob(catch, Vector3(0.12, 0.09, 0.105), 10, 6)
	var bright := _skin_solid(LIGHT, FINE)
	bright.blob(catch + eye.basis.y * 0.08, Vector3.ONE * 0.052, 8, 4)
	var end := Vector3(1.26, -1.36, -1.92)
	var path := Curve3D.new()
	path.add_point(catch, Vector3.ZERO, Vector3(0.31, -0.13, 0.03))
	path.add_point(Vector3(1.72, -1.07, -1.66), Vector3(0.12, 0.27, 0.01),
			Vector3(-0.075, -0.17, 0.01))
	path.add_point(end, Vector3(0.23, 0.0, 0.1))
	var step := path.get_baked_length() / LINKS
	for i in LINKS:
		var a := path.sample_baked(step * i)
		var b := path.sample_baked(step * (i + 1))
		_link(a, b, i % 2 == 0)
	chain.blob(end, Vector3(0.11, 0.12, 0.08), 10, 5)


func _link(a: Vector3, b: Vector3, even: bool) -> void:
	var tilt := Basis(Vector3.UP, 0.52 if even else -0.88)
	var turn := _frame(b - a, Vector3.FORWARD) * tilt
	var link := _solid(BRASS if even else LIGHT, Transform3D(turn, (a + b) * 0.5), FINE)
	var arc := []
	for i in 11:
		var angle := TAU * i / 10
		arc.append(Vector3(0.05 * cos(angle), 0.099 * sin(angle), 0.0))
	link.pipe(arc, 0.03, 5)
