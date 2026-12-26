# Ceremonial kaftans, sashes and robes embroidered over the fitted coat pattern.
extends "res://tools/tailoring.gd"

const EMERALD := "#006057"
const VERMILION := "#c33320"
const INDIGO := "#22153c"
const FUR := "#212029"


# The folded rays of a breast star or a sunburst, with alternating ridges and valleys.
func _rays(at: Transform3D, metal: String, count: int, size: float, hollow: float) -> void:
	var fan := _solid(metal, at, BARE)
	var centre := fan.at(Vector3.UP * size * 0.17)
	for i in count * 2:
		var turn := PI * i / count
		var out := Vector3(sin(turn), 0.0, cos(turn))
		var raised := i % 2 == 0
		fan.at(size * (out if raised else out * hollow + Vector3.DOWN * 0.14))
	for i in count * 2:
		fan.tri(centre, i + 1, (i + 1) % (count * 2) + 1, Vector3.UP)


func _carnation(angle: float, drop: float, silk: String) -> void:
	var at := _pin(angle, drop, 0.166)
	var stem := _solid(PALE_GOLD, at, BARE)
	stem.tube([Vector3.FORWARD * 0.243, Vector3.BACK * 0.046], [0.017, 0.027], 6)
	for side: float in SIDES:
		var leaf := Vector3(side * 0.09, 0.0, -0.122)
		stem.blob(leaf, Vector3(0.048, 0.025, 0.129), 6, 4, Basis(Vector3.UP, 0.82 * side))
	var bloom := _solid(silk, at, BARE)
	for i in 5:
		var axis := Basis(Vector3.UP, (i - 2) * 0.387)
		var centre := axis * Vector3.BACK * 0.129
		stem.blob(centre, Vector3(0.055, 0.027, 0.124), 6, 4, axis)
		bloom.blob(centre + Vector3.UP * 0.023, Vector3(0.031, 0.025, 0.093), 6, 4, axis)


func _royal_kaftan() -> void:
	_coat(EMERALD)
	_trim(BRONZE, -0.012, 0.186)
	_trim(PALE_GOLD, 0.022, 0.094, 0.188)
	_trim(GILT, 0.919, 1.011)
	_trim(BRONZE, 1.075, 1.125)
	var silk := [
		[0.0, -0.413, 0.413], [0.26, -0.344, 0.344], [0.5, -0.26, 0.26],
		[0.72, -0.219, 0.219], [0.95, -0.215, 0.215], [1.23, -0.249, 0.249],
	]
	_drape(IVORY, silk, 0.198)
	_tab(BRONZE, 0.0, 0.026, 0.0, 1.16, 0.224)
	for side: float in SIDES:
		var edge := []
		for cut: Array in silk:
			edge.append([cut[0], cut[2] - 0.028, cut[2] + 0.036])
		_panel(GILT, edge, 0.237, side, 0.134)
		_carnation(side * 0.57, 0.54, RUBY)
		for i in 7:
			_button(IVORY, side * (0.78 + i * 0.33), 0.142, 0.18, 0.047)
		for angle: float in [1.16, 1.89, 2.59]:
			_carnation(side * angle, 0.55, RUBY)
	for drop: float in [0.193, 0.559, 0.923]:
		_gem(_pin(0.0, drop, 0.23), BRONZE, EMERALD, 0.099)


func _parade_coat() -> void:
	_coat("#161c32")
	_trim(BRONZE, -0.01, 0.228)
	_trim(PALE_GOLD, 0.007, 0.071, 0.193)
	_trim(GILT, 0.154, 0.202, 0.19)
	_trim(BRONZE, 1.003, 1.089)
	for side: float in SIDES:
		_epaulette(GILT, BRONZE, side * 1.15, IVORY)
		for i in 7:
			_tab(GILT, side * (1.004 + 0.048 * i), 0.036, 0.201, 0.452, FACE)
		for drop: float in [0.343, 0.582, 0.821]:
			_tab(BRONZE, side * 0.158, 0.254, drop - 0.044, drop + 0.037, 0.168)
			_button(GILT, side * 0.296, drop, FACE, 0.061)
	_sash()
	var medal := _pin(-0.56, 0.432, 0.241)
	_rays(medal, SILVER, 12, 0.277, 0.55)
	_gem(medal.translated_local(Vector3.UP * 0.056), GILT, RUBY, 0.132)


func _sash() -> void:
	var border := []
	var ribbon := []
	for i in 16:
		var t := i / 15.0
		var angle := lerpf(1.042, -0.705, t)
		border.append([1.23 * t, angle - 0.33, angle + 0.33])
		ribbon.append([1.23 * t, angle - 0.263, angle + 0.263])
	_drape(GILT, border, 0.263, 1.0, 8)
	_drape("#dc1933", ribbon, 0.275, 1.0, 8)


func _velvet_kaftan() -> void:
	_coat("#171621")
	var front := [
		[0.0, -0.744, 0.744], [0.21, -0.638, 0.638], [0.45, -0.56, 0.56],
		[0.67, -0.507, 0.507], [0.897, -0.49, 0.49], [1.16, -0.51, 0.51],
		[1.41, -0.578, 0.578], [1.655, -0.63, 0.63], [1.94, -0.72, 0.72],
	]
	_drape("#c82d56", front, 0.158, 1.0, 16)
	_tab("#7d1c3c", 0.0, 0.041, 0.0, 1.29, 0.186)
	for side: float in SIDES:
		var edge := []
		for cut: Array in front:
			edge.append([cut[0], cut[2] - 0.051, cut[2] + 0.039])
		_panel("#362742", edge, 0.204, side, 0.118)
		_drape(BRONZE, edge, 0.215, side, 2)
		for drop: float in [0.147, 0.45, 0.752, 1.067]:
			_tab("#9d2346", side * 0.197, 0.342, drop - 0.068, drop + 0.068, FACE)
			_tab(BRONZE, side * 0.19, 0.314, drop - 0.022, drop + 0.022, 0.193)
			_button("#724021", side * 0.174, drop, 0.195, 0.092)
			_button("#cf943d", side * 0.174, drop, 0.239, 0.067)
		_carnation(side * 1.317, 0.43, RUBY)


func _fur_mantle() -> void:
	_coat("#e3b971")
	_trim(BRONZE, 1.044, 1.169)
	_trim(IVORY, 1.079, 1.132, 0.183)
	var opening := [
		[0.13, -0.621, 0.621], [0.368, -0.55, 0.55], [0.586, -0.454, 0.454],
		[0.78, -0.37, 0.37], [1.015, -0.33, 0.33], [1.248, -0.308, 0.308],
		[1.484, -0.249, 0.249], [1.813, -0.222, 0.222],
	]
	_drape(FUR, opening, 0.205, 1.0, 14)
	_strip(FUR, [[-0.072, SUNK], [-0.018, 0.196], [0.14, 0.288], [0.312, 0.316],
			[0.472, 0.259], [0.542, CLOTH]], FINE)
	for side: float in SIDES:
		var trim := []
		for cut: Array in opening:
			trim.append([cut[0], cut[2] - 0.026, cut[2] + 0.041])
		_panel("#35323a", trim, 0.222, side, 0.128)
		for i in 14:
			_tuft((0.374 + i * 0.2) * side, i)
	var pin := _pin(0.0, 0.349, 0.333)
	_rays(pin, SILVER, 10, 0.256, 0.675)
	_gem(pin.translated_local(Vector3.UP * 0.045), IVORY, "#18798e", 0.144)


func _tuft(angle: float, index: int) -> void:
	var at := _pin(angle, 0.366, 0.227)
	var colour := "#292732" if index % 3 == 0 else FUR
	var height := 0.194 + 0.035 * sin(1.726 * index)
	var turn := Basis(Vector3.UP, 0.27 * signf(angle))
	_solid(colour, at, BARE).blob(Vector3.ZERO, Vector3(0.254, 0.112, height), 9, 4, turn)


func _imperial_robe() -> void:
	_coat("#efaa21")
	_trim("#b92921", -0.009, 0.208)
	_trim(BLACK, 0.052, 0.18, 0.19)
	for side: float in SIDES:
		_crossed_collar(side, 0.203 if side > 0.0 else 0.237)
		_dragon(side * 1.125)
		_dragon(side * 2.158)
	_dragon(PI)
	_strip("#82221b", [[0.743, FACE], [0.78, 0.276], [0.99, 0.276], [1.051, FACE]])
	_trim(PALE_GOLD, 0.791, 0.83, 0.289)
	_trim(PALE_GOLD, 0.944, 0.98, 0.289)
	for i in 20:
		_tab("#f7e7ba", TAU * i / 20, 0.143, 0.786, 0.972, 0.31)
	_gem(_pin(0.0, 0.844, 0.318), PALE_GOLD, "#197354", 0.128)


func _crossed_collar(side: float, lift: float) -> void:
	var band := []
	var piping := []
	for i in 9:
		var angle := 0.522 - 0.091 * i
		band.append([0.099 * i, angle - 0.153, angle + 0.153])
		piping.append([0.099 * i, angle - 0.12, angle - 0.061])
	_drape("#23212b", band, lift, side, 4)
	_drape("#e12e22", piping, lift + 0.014, side, 2)


func _dragon(angle: float) -> void:
	var at := _pin(angle, 0.387, 0.167)
	_solid(BRONZE, at, BARE).lathe([[0.338, 0.015], [0.304, 0.036], [0.0, 0.036]], 24)
	_solid("#93352a", at, BARE).lathe([[0.294, 0.04], [0.0, 0.04]], 24)
	var gold := _solid(PALE_GOLD, at, BARE)
	var coil := [
		Vector3(-0.142, 0.065, 0.16), Vector3(0.023, 0.065, 0.208),
		Vector3(0.179, 0.065, 0.118), Vector3(0.13, 0.065, 0.005),
		Vector3(-0.096, 0.065, -0.017), Vector3(-0.197, 0.065, -0.139),
		Vector3(-0.078, 0.065, -0.227), Vector3(0.127, 0.065, -0.153),
	]
	gold.tube(coil, [0.056, 0.052, 0.053, 0.046, 0.049, 0.044, 0.03, 0.004], 6)
	gold.blob(coil[0], Vector3(0.094, 0.038, 0.069), 8, 4)
	gold.tube([coil[0], Vector3(-0.248, 0.063, 0.073)], [0.052, 0.032], 5)
	for i in [2, 4]:
		var sign_x := 1.0 if i == 2 else -1.0
		var foot: Vector3 = coil[i] + Vector3(sign_x * 0.076, 0.0, -0.123)
		gold.tube([coil[i], foot, foot + Vector3.LEFT * 0.066], [0.034, 0.024, 0.015], 5)
	var pearl := _solid(IVORY, at, BARE)
	pearl.blob(Vector3(-0.074, 0.087, 0.094), Vector3.ONE * 0.041, 7, 4)


func _sun_robe() -> void:
	_coat(VERMILION)
	_strip(INDIGO, [[-0.027, SUNK], [0.0, 0.167], [0.18, 0.211], [0.226, CLOTH]])
	_trim(GILT, 0.067, 0.12, 0.226)
	_trim(IVORY, 0.852, 0.944, 0.191)
	_trim(GILT, 0.974, 1.08)
	for side: float in SIDES:
		_dragon(side * 1.65)
		_mountains(side * 0.615)
		_mountains(side * 2.528)
	_disc_emblem(1.043, "#ffab26")
	_disc_emblem(-1.043, IVORY)
	_stars(0.0)
	_stars(PI)


func _disc_emblem(angle: float, colour: String) -> void:
	var at := _pin(angle, 0.517, 0.191)
	_solid(GILT, at, BARE).lathe([[0.182, 0.0], [0.162, 0.024], [0.0, 0.024]], 16)
	_solid(colour, at, BARE).lathe([[0.139, 0.031], [0.0, 0.031]], 16)


func _mountains(angle: float) -> void:
	var hills := _solid("#67b686", _pin(angle, 0.549, 0.159), BARE)
	for i in 3:
		var left := Vector3(-0.275 + i * 0.137, 0.01, -0.117)
		var top := left + Vector3(0.128, 0.0, 0.307 if i == 1 else 0.206)
		var right := left + Vector3.RIGHT * 0.26
		hills.tri(hills.at(left), hills.at(top), hills.at(right), Vector3.UP)


func _stars(angle: float) -> void:
	var stars := _solid(PALE_GOLD, _pin(angle, 0.51, 0.16), BARE)
	var chain := [Vector3(-0.267, 0, 0.039), Vector3(-0.065, 0, -0.102),
			Vector3(0.107, 0, 0.05), Vector3(0.271, 0, 0.086)]
	stars.pipe(chain, 0.016, 5)
	for p: Vector3 in chain:
		stars.blob(p, Vector3.ONE * 0.059, 8, 4)
