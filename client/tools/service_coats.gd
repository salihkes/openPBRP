# Naval dress and a shearling flight jacket cut to wrap the ball.
extends "res://tools/tailoring.gd"

const BLUE := "#304975"
const SUEDE := "#895133"
const HIDE := "#57311d"
const FLEECE := "#ebd3a5"


func _sailor_jumper() -> void:
	_coat(Service.CANVAS)
	_strip(Service.NAVY, [[-0.018, FACE], [0.213, FACE], [0.245, CLOTH]])
	_strip(Service.CANVAS, [[0.05, 0.183], [0.108, 0.183]])
	for side: float in SIDES:
		_panel(BLUE, [[0.0, 0.054, 0.547], [0.235, 0.021, 0.314],
				[0.593, 0.0, 0.079]], 0.211, side)
		_panel(Service.CANVAS, [[0.0, 0.386, 0.448], [0.256, 0.214, 0.279],
				[0.553, 0.033, 0.061]], 0.229, side)
		_panel(Service.NAVY, [[0.466, 0.015, 0.101], [0.811, 0.052, 0.20],
				[1.102, 0.157, 0.191]], 0.237, side)
		_tab(Service.NAVY, side * 1.517, 0.195, 0.233, 0.341, FACE)
		_back_flap(side)
	_button("#a9223b", 0.0, 0.51, 0.264, 0.144)


func _back_flap(side: float) -> void:
	for i in 6:
		var angle := side * (PI - 0.079 - i * 0.158)
		_tab(BLUE, angle, 0.16, 0.083, 0.881, FACE)
		for edge: float in [0.667, 0.762]:
			_tab(Service.CANVAS, angle, 0.16, edge, edge + 0.045, 0.191)
	for inset: float in [0.79, 0.875]:
		_tab(Service.CANVAS, (PI - inset) * side, 0.037, 0.087, 0.786, 0.19)


func _naval_tunic() -> void:
	_coat(Service.NAVY)
	_panel(Service.CANVAS, [[0.0, -0.203, 0.203], [0.214, -0.138, 0.138],
			[0.476, -0.009, 0.009]], 0.185)
	_tab("#101522", 0.0, 0.077, 0.012, 0.44, 0.209)
	_lapels("#233451", "#101422")
	for side: float in SIDES:
		for drop: float in [0.325, 0.596, 0.851, 1.114]:
			_button(BRASS, side * (0.392 - 0.124 * drop), drop, 0.17, 0.079)
		_epaulette(BRASS, "#d79a27", side * 1.173, "#ffe88d")
		for row in 3:
			var top := 0.461 + row * 0.154
			_tab(BRASS, side * 1.481, 0.468, top, top + 0.089, 0.183)
		_button(BRASS, side * 1.48, 0.359, 0.187, 0.106)
		_button(Service.NAVY, side * 1.48, 0.359, 0.241, 0.061)


func _flight_jacket() -> void:
	_coat("#75412a")
	_strip(HIDE, [[0.946, 0.137], [1.168, 0.163], [1.33, 0.116]])
	_strip(SUEDE, [[0.991, 0.178], [1.051, 0.18]])
	_strip(FLEECE, [[-0.058, SUNK], [-0.02, 0.211], [0.131, 0.251],
			[0.277, 0.203], [0.32, CLOTH]], FINE)
	_tab(HIDE, 0.0, 0.121, 0.167, 1.242, 0.211)
	_tab(NICKEL, 0.0, 0.041, 0.167, 1.242, 0.248)
	_tab(BRASS, 0.0, 0.074, 0.244, 0.534, 0.272)
	_button(HIDE, 0.0, 0.425, 0.281, 0.038)
	for side: float in SIDES:
		_panel(FLEECE, [[0.032, 0.017, 0.417], [0.211, 0.087, 0.492],
				[0.582, 0.211, 0.247]], 0.279, side)
		_pouch(side * 0.674, 0.391, 0.459, 1.014, HIDE, SUEDE, BRASS)
	_button(Service.NAVY, -1.431, 0.505, 0.194, 0.254)
	_button(Service.CANVAS, -1.431, 0.505, 0.308, 0.162)
	_button(Service.SCARLET, -1.431, 0.505, 0.39, 0.097)
