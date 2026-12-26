# Tunics, field jackets and webbing cut around the lower half of the ball.
extends "res://tools/tailoring.gd"


func _chevrons(colour: String, angle: float, lift: float) -> void:
	var braid := _skin_solid(colour)
	for stripe: float in [0.227, 0.419]:
		var top := _chevron_edge(angle, stripe, lift)
		var bottom := _chevron_edge(angle, stripe + 0.087, lift)
		braid.grid([top, bottom], Vector3.ZERO, Vector3.ZERO, false)


func _chevron_edge(angle: float, drop: float, lift: float) -> PackedVector3Array:
	var edge := PackedVector3Array()
	for k in range(-2, 3):
		var tip := 0.144 - absf(k) * 0.072
		edge.append(_point(angle + 0.072 * k, drop + tip, lift))
	return edge


func _baldric(strap: String, metal: String) -> void:
	var path := []
	for i in 11:
		var angle := lerpf(0.918, -0.365, float(i) / 10.0)
		path.append([float(i) / 11.0, angle - 0.141, angle + 0.141])
	_panel(strap, path, 0.276, -1.0, 0.18)
	_panel(metal, [[0.173, 0.426, 0.591], [0.418, 0.452, 0.617]], 0.314, -1.0)
	_panel(strap, [[0.188, 0.464, 0.554], [0.372, 0.483, 0.573]], 0.341, -1.0)


func _prussian_tunic() -> void:
	_coat(Service.DRESS_BLUE)
	_strip(Service.SCARLET, [[-0.064, SUNK], [0.0, FACE], [0.21, FACE], [0.24, CLOTH]], FINE)
	_strip(BRASS, [[0.02, 0.185], [0.079, 0.185]])
	_tab(Service.SCARLET, 0.0, 0.032, 0.21, 0.79, FACE)
	for side: float in SIDES:
		for drop: float in [0.367, 0.604]:
			_button(BRASS, side * 0.139, drop, 0.139, 0.076)
		for angle: float in [0.116, 0.221]:
			_tab("#fff0c9", side * angle, 0.076, 0.094, 0.213, 0.216)
		_epaulette(Service.SCARLET, BRASS, side * 1.16, BRASS)
		for k in 5:
			_tab(BRASS, side * (1.032 + k * 0.065), 0.046, 0.194, 0.433, FACE)
		_tab(Service.SCARLET, side * 2.946, 0.04, 0.244, 0.786, FACE)
		_button(BRASS, side * 2.946, 0.56, FACE)
	_belt(BLACK, BRASS)


func _field_grey() -> void:
	_coat(Service.FIELD_GREY)
	_placket("#4d5e50", "#abb0a0")
	_lapels(Service.FIELD_GREEN, Service.SCARLET)
	_belt("#362924", NICKEL)
	for side: float in SIDES:
		_epaulette("#536353", Service.SCARLET, side * 1.16, NICKEL)
		for i in 3:
			_pouch(side * (0.374 + i * 0.165), 0.15, 0.51, 1.13, "#38271b", LEATHER, NICKEL)
		_panel("#423128", [[0.03, 2.09, 2.208], [0.235, 2.25, 2.376],
				[0.43, 2.414, 2.536], [0.63, 2.633, 2.754], [0.843, 2.849, 2.971]],
				FACE, side)
		_pouch(side * 1.712, 0.291, 0.451, 0.97, "#38271b", LEATHER, NICKEL)


func _horizon_blue() -> void:
	_coat(Service.HORIZON)
	_lapels("#537796", "#354d67")
	_tab(Service.SLATE, 0.0, 0.018, 0.0, 0.8, 0.142)
	for side: float in SIDES:
		for drop: float in [0.222, 0.443]:
			_button(NICKEL, side * 0.065, drop, 0.154, 0.059)
		_tab(Service.SCARLET, side * 0.223, 0.105, 0.12, 0.215, 0.253)
		_epaulette("#7fa4bc", Service.SLATE, side * 1.15, NICKEL)
		_pouch(side * 1.497, 0.24, 0.451, 0.963, LEATHER, "#985934", BRASS)
	_belt(LEATHER, BRASS)
	_baldric("#985934", BRASS)


func _closed_collar(outer: String, folded: String) -> void:
	_strip(outer, [[-0.042, SUNK], [0.0, FACE], [0.151, FACE], [0.2, CLOTH]], FINE)
	for side: float in SIDES:
		_panel(folded, [[0.0, 0.013, 0.44], [0.161, 0.035, 0.39],
				[0.32, 0.151, 0.183]], 0.217, side)


func _brace(side: float, colour: String, buckle: String) -> void:
	_panel(colour, [[-0.03, 0.769, 0.949], [0.202, 0.663, 0.842],
			[0.401, 0.553, 0.724], [0.736, 0.47, 0.635]], 0.199, side)
	_tab(buckle, side * 0.669, 0.214, 0.292, 0.409, 0.233)
	_tab(colour, side * 0.669, 0.131, 0.257, 0.448, 0.248)
	_panel(colour, [[-0.01, 2.181, 2.418], [0.215, 2.488, 2.703],
			[0.462, 2.763, 2.997], [0.632, 3.017, 3.25], [0.86, 3.252, 3.491]],
			0.237 if side > 0.0 else 0.207, side)


func _service_dress() -> void:
	var web := "#c2ab72"
	_coat(Service.KHAKI)
	_closed_collar("#695837", "#a99463")
	_placket("#927e52", BRASS)
	_belt(web, BRASS)
	for side: float in SIDES:
		_brace(side, web, BRASS)
		for i in 3:
			_pouch(side * (0.357 + i * 0.164), 0.15, 0.625, 1.134, "#918253", web, BRASS)
		for i in 2:
			_pouch(side * (0.433 + i * 0.167), 0.156, 0.31, 0.682, "#918253", web, BRASS)
		_epaulette("#a9945f", Service.KHAKI_SHADE, side * 1.16, BRASS)
		_chevrons("#dac58f", side * 1.367, 0.14)


func _combat_vest() -> void:
	_coat(Service.WEBBING)
	_strip(Service.OLIVE, [[0.71, FACE], [0.9, FACE], [1.11, FACE]], FINE)
	_tab(Service.OLIVE, 0.0, 0.28, 0.036, 0.78, FACE)
	for side: float in SIDES:
		_pouch(side * 2.017, 0.29, 0.36, 1.04, "#515f37", "#809054", BLACK)
		_panel(Service.OLIVE, [[-0.06, 0.75, 0.983], [0.244, 0.62, 0.862],
				[0.56, 0.498, 0.77], [0.99, 0.421, 0.698]], 0.198, side, 0.12)
		_tab("#25291e", side * 0.808, 0.243, 0.08, 0.211, 0.239)
		_tab("#8c9662", side * 0.808, 0.15, 0.1, 0.188, 0.268)
		_pouch(side * 0.523, 0.232, 0.406, 1.06, "#515f37", "#809054", BLACK)
		_pouch(side * 0.27, 0.22, 0.41, 1.117, "#515f37", "#809054", BLACK)
		_pouch(side * 1.174, 0.226, 0.36, 0.91, "#515f37", "#809054", BLACK)
		_webbing(side)
	for row: float in [0.215, 0.46, 0.705]:
		_tab("#25291e", 0.0, 0.192, row, row + 0.112, 0.211)


func _webbing(side: float) -> void:
	for row: float in [0.47, 0.642, 0.813]:
		_tab("#819063", side * 0.794, 0.226, row, row + 0.082, 0.25)
		for k in 5:
			_tab(Service.OLIVE, side * (2.292 + k * 0.187), 0.156, row, row + 0.082, 0.208)


func _woodland_camo() -> void:
	_fatigues(WOODLAND, "#515b35", "#959a6b")


func _desert_camo() -> void:
	_fatigues(DESERT, "#8b643e", "#e0c08b")
	_baldric("#b28655", "#48392d")


func _fatigues(pattern: Array, tape: String, patch: String) -> void:
	var shell := Solid.new()
	_tailor(shell, 12)
	_camouflage(shell, _cloth_normal, pattern)
	_lapels(pattern[0], pattern[-1])
	_placket(tape, BLACK)
	_belt(tape, "#3b362c")
	for side: float in SIDES:
		_tab(tape, side * 0.527, 0.309, 0.069, 0.265, 0.182)
		_tab(patch, side * 0.527, 0.223, 0.118, 0.214, 0.202)
		_pouch(side * 0.927, 0.232, 0.33, 0.82, pattern[0], tape, pattern[-1])
		_tab(tape, side * 1.445, 0.359, 0.153, 0.714, 0.191)
		_chevrons(patch, side * 1.445, 0.204)


func _cloth_normal(point: Vector3) -> Vector3:
	return point.normalized()


func _standing_collar(colour: String, piping: String) -> void:
	_strip(colour, [[-0.066, SUNK], [-0.008, FACE], [0.243, FACE], [0.287, CLOTH]], FINE)
	_strip(piping, [[-0.013, 0.181], [0.041, 0.183]])
	_tab(piping, 0.0, 0.029, 0.0, 0.25, 0.182)


func _breast_pocket(side: float, bag: String, flap: String, stud: String) -> void:
	_tab(bag, side * 0.482, 0.352, 0.246, 0.784, 0.144)
	_tab(flap, side * 0.482, 0.064, 0.239, 0.78, 0.167)
	_panel(flap, [[0.226, 0.29, 0.674], [0.356, 0.292, 0.674],
			[0.484, 0.45, 0.514]], 0.194, side)
	_button(stud, 0.482 * side, 0.339, 0.209, 0.048)


func _ottoman_field() -> void:
	_coat("#bda36f")
	_closed_collar("#a48a59", "#d3ba88")
	_placket("#af935e", "#838276")
	_belt("#643b22", "#c3a057")
	for side: float in SIDES:
		_epaulette("#cdb07b", "#84653d", side * 1.165, "#838276")
		for i in 3:
			_pouch(side * (0.36 + i * 0.18), 0.171, 0.596, 1.123, "#522b1d", "#774123",
					"#b28648")
		_panel("#e2c991", [[1.163, 0.47, 0.955], [1.284, 0.492, 0.945],
				[1.443, 0.69, 0.738]], 0.178, side)
		_tab("#b19663", side * 2.544, 0.116, 0.392, 0.836, 0.162)
	_baldric("#774123", "#c6a05c")


func _austrian_field() -> void:
	_coat("#8499a5")
	_standing_collar("#637c8b", "#597384")
	_tab("#536978", 0.042, 0.024, 0.267, 0.785, FACE)
	_belt("#603827", "#c2a157")
	for side: float in SIDES:
		for i in 3:
			_tab("#b22231", side * (0.136 + 0.209 * i), 0.209, -0.024, 0.222, 0.2)
		_rank_star(side * 0.153)
		_breast_pocket(side, "#698594", "#9aafbc", "#526776")
		_epaulette("#8398a5", "#5d727e", side * 1.138, "#47463b")
		for i in 2:
			_pouch((0.827 + i * 0.211) * side, 0.196, 0.658, 1.162, "#512e1c", "#784a29",
					"#c2a157")


func _rank_star(angle: float) -> void:
	var at := _point(angle, 0.111, 0.219)
	var star := _solid("#fff5d9", Transform3D(_frame(at, Vector3.UP), at), BARE)
	var centre := star.at(Vector3.UP * 0.037)
	for i in 12:
		star.at(_level(TAU * i / 12) * (0.106 if i % 2 == 0 else 0.047))
	for i in 12:
		star.tri(centre, i + 1, (i + 1) % 12 + 1, Vector3.UP)


func _russian_field() -> void:
	_coat("#918f59")
	_standing_collar("#797b4b", "#aaab72")
	_tab("#717348", -0.088, 0.113, 0.153, 0.734, 0.186)
	for drop: float in [0.178, 0.42, 0.643]:
		_button("#57472c", -0.087, drop, 0.195, 0.062)
	_belt("#302619", "#c0a047")
	for side: float in SIDES:
		_epaulette("#96925b", "#605c36", side * 1.173, "#bf9f41")
		_pouch(0.446 * side, 0.389, 0.477, 1.169, "#362921", "#523926", "#936d38")
		_tab("#3a271e", side * 0.446, 0.064, 0.6, 1.118, 0.322)
		_button("#ab8849", 0.446 * side, 1.017, 0.327, 0.044)
	_roll()


func _roll() -> void:
	var path := []
	var widths := []
	for i in 33:
		var a := PI * i / 16
		var drop := 0.631 + 0.656 * sin(a)
		path.append(_point(a, drop, 0.345))
		widths.append(0.144 + 0.017 * sin(4.0 * a))
	_skin_solid("#78634d", FINE).tube(path, widths, 10)
	for j: int in [4, 12, 23, 25]:
		var axis := (path[j + 1] as Vector3).direction_to(path[j - 1]) * 0.067
		_skin_solid("#422d1e").pipe([path[j] + axis, path[j] - axis], 0.169, 10)


func _american_field() -> void:
	_coat("#7c7148")
	_standing_collar("#6c6139", "#9c8d5f")
	_placket("#736843", "#564329")
	_belt("#a18b5a", "#665638")
	for side: float in SIDES:
		_button("#4d402a", 0.218 * side, 0.114, 0.203, 0.096)
		_button("#ad9245", 0.218 * side, 0.114, 0.246, 0.047)
		_breast_pocket(side, "#645a36", "#948253", "#473c28")
		_epaulette("#8a7e51", "#544e2e", side * 1.184, "#594a27")
		_cartridge_belt(side, "#86734a", "#b4a172")


func _cartridge_belt(side: float, cloth: String, flap: String) -> void:
	for i in 5:
		var angle := side * (0.345 + i * 0.225)
		_pouch(angle, 0.211, 0.699, 1.185, cloth, flap, "#51412c")
		_button("#3a3226", angle, 1.121, 0.27, 0.029)


func _m41_jacket() -> void:
	_coat("#b9aa78")
	_lapels("#cdbd8b", "#7c714c")
	_placket("#c1b381", "#665135")
	_strip("#a08e60", [[0.902, 0.154], [1.132, 0.144]])
	for side: float in SIDES:
		_epaulette("#d2c08f", "#907f4f", side * 1.18, "#554029")
		_panel("#665a37", [[0.334, 0.705, 0.777], [0.599, 0.494, 0.582],
				[0.891, 0.304, 0.392]], 0.16, side)
		_panel("#cfbf8d", [[0.334, 0.761, 0.834], [0.599, 0.549, 0.628],
				[0.891, 0.36, 0.44]], 0.182, side)
		_tab("#c1b07b", side * 1.385, 0.453, 0.901, 1.119, 0.187)
		_button("#624c2b", side * 1.251, 1.008, 0.202)
		_chevrons("#45432d", side * 1.44, 0.147)


func _battledress() -> void:
	var canvas := "#929067"
	_coat("#75633e")
	_closed_collar("#554623", "#847345")
	_tab("#67532d", 0.0, 0.103, 0.093, 0.821, 0.155)
	_belt(canvas, "#a59a62")
	for side: float in SIDES:
		_epaulette("#816d40", "#51452e", side * 1.127, "#4c3928")
		_breast_pocket(side, "#675732", "#897649", "#594631")
		_brace(side, canvas, BRASS)
		_tab("#65653e", 0.603 * side, 0.361, 0.304, 1.15, 0.261)
		_tab(canvas, 0.603 * side, 0.395, 0.298, 0.597, 0.31)
		_tab("#a7a373", 0.603 * side, 0.109, 0.271, 0.753, 0.333)
		_button("#49412e", 0.603 * side, 0.695, 0.347, 0.05)
