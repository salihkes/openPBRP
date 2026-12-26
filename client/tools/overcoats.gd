# Open-front cloaks, overcoats and sash-bound garments fitted to the lower body.
extends "res://tools/tailoring.gd"

const CERISE := "#ab1339"
const MULBERRY := "#771537"
const AUBERGINE := "#352238"
const FOREST := "#11504d"
const TEAL := "#1e938c"
const SKY := "#117bb4"
const AZURE := "#0d4775"
const MARIGOLD := "#ffbc20"
const SERGE := "#d41326"
const NAVY := "#202339"
const CAMEL := "#b8895c"
const SAND := "#e6bf8a"
const HORN := "#523527"
const ABAYA := "#1e1b23"
const ZARI := "#dec27b"


func _bishop_cape() -> void:
	var cape := [
		[-0.127, 0.147, SUNK], [-0.054, 0.149, 0.454], [0.182, 0.157, 0.461],
		[0.429, 0.212, 0.465], [0.692, 0.251, 0.474], [0.942, 0.294, 0.463],
		[1.151, 0.335, 0.462], [1.448, 0.39, 0.458], [1.751, 0.47, 0.441],
		[1.97, 0.528, 0.382], [2.216, 0.566, 0.163], [2.334, 0.624, SUNK],
	]
	_outer(IVORY, cape, 0.047)
	_binding(CERISE, cape.slice(1, 9), 0.0, 0.203, 0.493)
	for edge: float in [0.012, 0.157]:
		_binding(GILT, cape.slice(1, 9), edge, 0.039, 0.52)
	_outer(PALE_GOLD, [[-0.154, 0.141, SUNK], [-0.1, 0.149, 0.564],
			[0.027, 0.15, 0.571], [0.126, 0.152, 0.377]])
	_drape(GILT, [[0.063, -0.271, 0.271], [0.241, -0.271, 0.271]], 0.569)
	_gem(_pin(0.0, 0.154, 0.582), PALE_GOLD, "#592095", 0.154)
	for side: float in SIDES:
		_cross(0.347 * side, 0.736, 0.526)
		_cross(0.469 * side, 1.312, 0.524)
	_back_yoke()


func _cross(angle: float, drop: float, lift: float) -> void:
	var badge := _solid(GILT, _pin(angle, drop, lift), BARE)
	badge.box(Vector3.ZERO, Vector3(0.071, 0.037, 0.242))
	badge.box(Vector3(0.0, 0.003, 0.035), Vector3(0.188, 0.039, 0.067))


func _back_yoke() -> void:
	_drape(GILT, [[0.044, 2.554, 3.729], [0.48, 2.687, 3.596],
			[0.787, 2.96, 3.323], [0.926, 3.126, 3.157]], 0.58, 1.0, 15)
	_drape(CERISE, [[0.056, 2.607, 3.676], [0.43, 2.754, 3.529],
			[0.725, 2.987, 3.296], [0.834, 3.128, 3.155]], 0.616, 1.0, 15)
	var pin := _solid(GILT, _pin(PI, 0.368, 0.636), BARE)
	pin.box(Vector3.ZERO, Vector3(0.111, 0.055, 0.594))
	pin.box(Vector3(0.0, 0.004, 0.103), Vector3(0.426, 0.058, 0.114))


func _salwar() -> void:
	_coat(MULBERRY)
	var rows := []
	for d: float in [0.226, 0.393, 0.586, 0.883, 1.123, 1.322, 1.557, 1.824, 2.037]:
		var row := PackedVector3Array()
		for i in 144:
			var a := TAU * i / 144
			var ripple := 0.061 * cos(24 * a)
			var lift := CLOTH + (0.119 + ripple) * sin(PI * (d - 0.226) / 1.811)
			row.append(_point(a, d, lift))
		rows.append(row)
	_skin_solid(CERISE).grid(rows, Vector3.ZERO, Vector3.ZERO, true)
	_sash_wrap(FOREST, TEAL, 0.0)
	_trim(PALE_GOLD, 0.089, 0.144, 0.364)
	_trim(PALE_GOLD, 0.226, 0.258, 0.364)
	_sash_end(0.602, 0.434, FOREST, TEAL)
	for side: float in SIDES:
		for i in 4:
			_silver_leaf(side * (PI / 3 + i * PI / 6))


func _silver_leaf(angle: float) -> void:
	var thread := _solid(PALE_GOLD, _pin(angle, 0.819, 0.272), BARE)
	thread.tube([Vector3.ZERO, Vector3.BACK * 0.174], [0.024, 0.019], 5)
	for side: float in SIDES:
		var tilt := Basis(Vector3.UP, side * 0.828)
		thread.blob(Vector3(0.063 * side, -0.006, 0.07), Vector3(0.039, 0.04, 0.087), 7, 3, tilt)
	thread.blob(Vector3(0.0, -0.027, 0.153), Vector3(0.039, 0.05, 0.086), 7, 3)


func _sash_wrap(shade: String, silk: String, at: float) -> void:
	_strip(shade, [[at - 0.016, CLOTH], [at, 0.284], [at + 0.217, 0.345],
			[at + 0.378, 0.314], [at + 0.438, CLOTH]], FINE)
	_strip(silk, [[at + 0.034, 0.278], [at + 0.086, 0.351], [at + 0.151, 0.357],
			[at + 0.217, 0.313]])
	_strip(silk, [[at + 0.2, 0.309], [at + 0.25, 0.345], [at + 0.356, 0.349],
			[at + 0.387, 0.288]])


func _sash_end(angle: float, at: float, shade: String, silk: String) -> void:
	var rows := [
		[at - 0.213, angle - 0.068, angle + 0.093],
		[at + 0.029, angle - 0.091, angle + 0.11],
		[at + 0.36, angle - 0.185, angle + 0.017],
		[at + 0.669, angle - 0.254, angle - 0.04],
	]
	_panel(shade, rows, 0.348, 1.0, 0.245)
	_drape(silk, rows, 0.36, 1.0, 5)
	_tab(PALE_GOLD, angle - 0.131, 0.178, at + 0.517, at + 0.573, 0.376)
	for i in 5:
		var a := angle - 0.242 + i * 0.047
		var start := _point(a, at + 0.648, 0.362)
		var end := _point(a - 0.04, at + 0.837, 0.371)
		_skin_solid(GILT).tube([start, end], [0.023, 0.032], 5)
	var fold := _pin(angle, at - 0.195, 0.349)
	_solid(silk, fold, FINE).blob(Vector3.ZERO, Vector3(0.187, 0.068, 0.124))


func _deel() -> void:
	_coat(SKY)
	_strip(AZURE, [[-0.078, SUNK], [-0.049, 0.241], [0.149, 0.223], [0.179, CLOTH]], FINE)
	_trim(PALE_GOLD, -0.049, 0.005, 0.256)
	var edge := [
		[0.12, -0.136, 0.651], [0.213, -0.121, 0.732], [0.314, 0.427, 0.812],
		[0.456, 0.611, 0.815], [0.763, 0.641, 0.806],
	]
	_drape(AZURE, edge, 0.243)
	_drape(PALE_GOLD, [[0.133, -0.124, 0.599], [0.167, -0.114, 0.63]], 0.26)
	_panel(GILT, [[0.161, 0.599, 0.661], [0.302, 0.696, 0.759], [0.599, 0.704, 0.76]], 0.263)
	for a: float in [-0.088, 0.193, 0.476]:
		_button(BRASS, a, 0.167, 0.274, 0.067)
	for d: float in [0.315, 0.507]:
		_tab(AZURE, 0.691, 0.34, d - 0.049, d + 0.049, 0.273)
		_button(BRASS, 0.605, d, 0.298, 0.071)
	_sash_wrap(OCHRE, MARIGOLD, 0.582)
	_sash_end(-0.812, 0.978, OCHRE, MARIGOLD)
	_trim(AZURE, 1.386, 1.663, FACE)
	_trim(PALE_GOLD, 1.515, 1.589, 0.196)


func _red_serge() -> void:
	_coat(SERGE)
	_strip(NAVY, [[-0.053, SUNK], [-0.031, 0.192], [0.197, 0.201], [0.246, CLOTH]], FINE)
	_trim(MARIGOLD, -0.034, 0.009, 0.206)
	_placket(SERGE, BRASS)
	for side: float in SIDES:
		_epaulette(NAVY, MARIGOLD, side * 1.294, BRASS)
		_button(GILT, side * 0.343, 0.088, 0.204, 0.064)
		_pouch(side * 0.539, 0.305, 0.228, 0.676, Service.SCARLET, SERGE, BRASS)
	_belt(LEATHER, BRASS)
	_shoulder_belt()


func _shoulder_belt() -> void:
	var front := []
	var rear := []
	for i in 17:
		var t := i / 16.0
		var a := lerpf(1.013, -0.535, t)
		var b := lerpf(2.166, 3.683, t)
		front.append([0.864 * t, a - 0.094, a + 0.094])
		rear.append([0.864 * t, b - 0.094, b + 0.094])
	_panel(LEATHER, front, 0.386, 1.0, 0.268)
	_panel(LEATHER, rear, 0.218, 1.0, 0.131)
	_drape(LEATHER, [[-0.017, 0.945, 2.231], [0.114, 0.945, 2.231]], 0.271)
	_panel(BRASS, [[0.164, 0.633, 0.853], [0.318, 0.399, 0.622]], 0.416)
	_panel(LEATHER, [[0.18, 0.652, 0.792], [0.303, 0.453, 0.593]], 0.436)


func _frock_coat() -> void:
	_jacket(AUBERGINE)
	var peak := [
		[-0.015, 0.301, 0.384], [0.112, 0.256, 0.339], [0.152, 0.252, 0.531],
		[0.362, 0.192, 0.429], [0.687, 0.098, 0.231], [1.009, 0.006, 0.024],
	]
	for side: float in SIDES:
		_suit_lapel(peak, side, "#643859", "#915575")
		for d: float in [0.581, 0.93, 1.357]:
			_button(BRASS, 0.392 * side, d, 0.219, 0.068)
		_button(BRASS, 2.871 * side, 0.784, 0.184, 0.069)
		_panel("#643859", [[0.873, 2.83, 2.916], [1.473, 2.754, 2.862],
				[2.252, 2.567, 2.781]], 0.166, side)
	_trim(BLACK, 1.102, 1.149, 0.139)


func _bisht() -> void:
	var cloak := [
		[-0.127, 0.426, SUNK], [-0.046, 0.426, 0.469], [0.124, 0.379, 0.463],
		[0.327, 0.328, 0.473], [0.557, 0.279, 0.467], [0.867, 0.235, 0.474],
		[1.135, 0.206, 0.423], [1.341, 0.193, 0.413], [1.729, 0.18, 0.406],
		[2.053, 0.177, 0.335], [2.369, 0.176, SUNK],
	]
	_outer(ABAYA, cloak, 0.096)
	_outer(ZARI, [[-0.129, 0.43, SUNK], [-0.064, 0.435, 0.503],
			[0.027, 0.43, 0.513], [0.097, 0.425, 0.463]], 0.09, BARE)
	var cuts := cloak.slice(1, 9)
	_binding(ZARI, cuts, 0.0, 0.115, 0.497)
	_binding(BRONZE, cuts, 0.024, 0.062, 0.512)
	_binding(PALE_GOLD, cuts, 0.039, 0.028, 0.527)
	for side: float in SIDES:
		_tassel(side, 1.208 if side > 0.0 else 1.447)


func _tassel(side: float, foot: float) -> void:
	var path := []
	for i in 9:
		var t := i / 8.0
		var a := 0.333 - 0.162 * sin(PI * t) - 0.079 * t
		path.append(_point(side * a, lerpf(0.471, foot, t), 0.552))
	_skin_solid(GILT).pipe(path, 0.029, 6)
	_button(PALE_GOLD, side * 0.333, 0.472, 0.547, 0.072)
	var at := Transform3D(_frame((path[7] - path[8]).normalized(), -path[8]), path[8])
	_solid(ZARI, at, BARE).lathe([
		[0.0, -0.248], [0.096, -0.238], [0.046, -0.069], [0.082, -0.033],
		[0.044, 0.01], [0.0, 0.04],
	], 10)
	_solid(BRONZE, at, BARE).lathe([[0.057, -0.093], [0.057, -0.069]], 10)


func _trench_coat() -> void:
	var rain := [
		[-0.094, 0.428, SUNK], [-0.046, 0.432, 0.421], [0.217, 0.349, 0.434],
		[0.445, 0.262, 0.439], [0.673, 0.165, 0.436], [0.861, 0.021, 0.412],
		[1.026, 0.027, 0.417], [1.387, 0.024, 0.421], [1.785, 0.026, 0.398],
		[2.055, 0.039, 0.319], [2.177, 0.046, SUNK],
	]
	_outer(CAMEL, rain, 0.046)
	_storm_collar()
	_tab(CAMEL, 0.0, 0.183, 0.811, 1.821, 0.485)
	for side: float in SIDES:
		_tab(HORN, side * 1.141, 0.288, -0.056, 0.23, 0.498)
		_tab(SAND, side * 1.141, 0.263, -0.051, 0.199, 0.526)
		_button(HORN, side * 1.141, 0.091, 0.543)
		_panel(SAND, [[0.536, 0.792, 0.863], [0.838, 0.856, 0.933],
				[1.362, 1.05, 1.124]], 0.513, side, 0.122)
		for d: float in [0.421, 0.841, 1.446]:
			_button(HORN, 0.482 * side, d, 0.51, 0.071)
	_strip(SAND, [[0.957, 0.387], [0.993, 0.517], [1.162, 0.52], [1.225, 0.388]], FINE)
	_tab(HORN, 0.0, 0.271, 0.95, 1.216, 0.567)
	_tab(CAMEL, 0.0, 0.189, 0.996, 1.172, 0.589)


func _storm_collar() -> void:
	var turn := [
		[-0.076, 0.415, 0.785], [0.11, 0.369, 0.708], [0.161, 0.349, 0.569],
		[0.224, 0.319, 0.641], [0.449, 0.238, 0.385], [0.705, 0.121, 0.135],
	]
	for side: float in SIDES:
		_panel(HORN, turn, 0.51, side, 0.121)
		_drape(SAND, turn, 0.54, side, 5)
	_rain_guard()


func _rain_guard() -> void:
	var rows := []
	for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var row := PackedVector3Array()
		for i in 43:
			var a := (i - 21) / 21.0
			var drop := 0.016 + t * (0.708 - 0.311 * absf(a))
			row.append(_point(PI + (1.61 - t * 0.184) * a, drop, 0.53))
		rows.append(row)
	_skin_solid(SAND).grid(rows, Vector3.ZERO, Vector3.ZERO, false)
	_button(HORN, PI, 0.6, 0.557)
