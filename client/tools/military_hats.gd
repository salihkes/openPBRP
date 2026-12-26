# Dress caps and steel, leather and composite helmets, modelled in the ball's own units.
extends "res://tools/headgear_parts.gd"

const BRONZE := "#a56926"
const LEATHER := "#252631"
const SAND := "#9f774b"


func _pickelhaube() -> void:
	var at := _on_top(1.55, -0.095, 0.03, 0.0)
	var hide := _solid(LEATHER, at)
	hide.lathe([
		[0.0, 0.0], [1.51, 0.0], [1.58, 0.09], [1.58, 0.27], [1.51, 0.61],
		[1.36, 0.91], [1.13, 1.12], [0.77, 1.26], [0.35, 1.32], [0.0, 1.34],
	], AROUND)
	_visor(at, _twin_peaks)
	_spike(at)
	_chin_scales(at)
	_eagle(at * Transform3D(Basis(Vector3.RIGHT, 0.37), Vector3(0.0, 0.71, -1.51)))


func _twin_peaks(angle: float) -> Vector2:
	var size := pow(absf(cos(angle)), 2.5)
	return Vector2(0.49, -0.17) * size


func _spike(at: Transform3D) -> void:
	var mount := _solid(BRASS, at, FINE)
	mount.lathe([
		[0.48, 1.25], [0.48, 1.33], [0.33, 1.4], [0.23, 1.47], [0.21, 1.59],
		[0.26, 1.61], [0.26, 1.67], [0.19, 1.7], [0.12, 1.92], [0.0, 2.49],
	], 24)
	_solid(BRONZE, at, BARE).lathe([[0.23, 1.47], [0.224, 1.56]], 24)
	for i in 4:
		mount.blob(_level(i * PI * 0.5) * 0.37 + Vector3.UP * 1.375, Vector3.ONE * 0.058, 8, 4)


func _chin_scales(at: Transform3D) -> void:
	var scales := _solid(BRASS, at, FINE)
	for i in range(-10, 11):
		var angle := i * 0.14
		var centre := _level(angle) * 1.605 + Vector3.UP * (0.19 + 0.06 * angle * angle)
		scales.box(centre, Vector3(0.226, 0.14, 0.063), Basis(Vector3.UP, -angle))
	for side: float in SIDES:
		var place := Transform3D(_frame(Vector3.RIGHT * side, Vector3.UP),
				Vector3(1.57 * side, 0.34, -0.07))
		_cockade(at * place.rotated_local(Vector3.RIGHT, PI * 0.5), side > 0.0)


# The Reich cockade sits on the wearer's right, the Prussian one on the left.
func _cockade(at: Transform3D, imperial: bool) -> void:
	_disc(at, BLACK, 0.259, 0.046, BADGE, 0.093)
	_disc(at, "#eee9d8", 0.194, 0.077)
	_disc(at, Service.SCARLET if imperial else BLACK, 0.14, 0.108)
	_disc(at, BRASS, 0.083, 0.135, BARE, 0.168)


func _eagle(at: Transform3D) -> void:
	var crest := _solid(BRASS, at, BADGE)
	var wing := [
		[0.05, 0.08], [0.26, 0.23], [0.79, 0.34], [0.69, 0.16], [0.47, 0.10],
		[0.70, 0.08], [0.59, -0.04], [0.39, -0.05], [0.58, -0.10], [0.43, -0.19],
		[0.19, -0.1], [0.08, -0.13],
	]
	_stamp(crest, wing, 0.37)
	_stamp(crest, wing.map(func(p): return [-p[0], p[1]]), 0.37)
	_stamp(crest, [
		[-0.2, -0.34], [-0.11, -0.14], [-0.16, 0.09], [-0.05, 0.17], [-0.07, 0.23],
		[-0.05, 0.31], [0.067, 0.31], [0.167, 0.23], [0.055, 0.21], [0.16, 0.09],
		[0.11, -0.14], [0.2, -0.34], [0.0, -0.3],
	], 0.0, 0.072)
	var crown := _solid(GILT, at.translated_local(Vector3.FORWARD * 0.014), BADGE)
	_stamp(crown, [[-0.084, 0.3], [-0.12, 0.407], [-0.034, 0.37], [0.0, 0.46],
			[0.05, 0.37], [0.128, 0.407], [0.083, 0.30]])
	_regalia(at)
	_monogram(at.translated_local(Vector3.FORWARD * 0.082), "FR", BRONZE)


func _regalia(at: Transform3D) -> void:
	var gold := _solid(GILT, at, BADGE)
	for side: float in SIDES:
		gold.tube([Vector3(0.096 * side, -0.065, -0.04),
				Vector3(0.355 * side, -0.24, 0.0)], [0.046, 0.032], 6)
	var orb := Vector3(-0.377, -0.229, -0.044)
	gold.blob(orb, Vector3(0.103, 0.094, 0.073), 12, 6)
	gold.box(orb + Vector3.UP * 0.11, Vector3(0.027, 0.106, 0.03))
	gold.box(orb + Vector3.UP * 0.127, Vector3(0.084, 0.025, 0.03))
	var tip := Vector3(0.68, 0.066, 0.049)
	gold.tube([Vector3(0.273, -0.307, -0.069), tip], [0.024, 0.031], 6)
	gold.blob(tip, Vector3.ONE * 0.061, 8, 4)


func _monogram(at: Transform3D, letters: String, colour: String) -> void:
	var ink := _solid(colour, at, BADGE)
	for i in letters.length():
		var x := ((letters.length() - 1) * 0.5 - i) * 0.109
		var centre := Vector3(x, 0.007, 0.0)
		var stroke := Vector3(0.027, 0.157, 0.018)
		if letters[i] == "J":
			ink.box(centre + Vector3(0.029, -0.071, 0.0), Vector3(0.08, 0.026, 0.018))
		if letters[i] in ["J", "I"]:
			ink.box(centre, stroke)
			continue
		ink.box(centre + Vector3.RIGHT * 0.034, stroke)
		for y: float in [0.066, 0.0]:
			ink.box(centre + Vector3.UP * y, Vector3(0.078, 0.026, 0.018))
		if letters[i] == "R":
			ink.box(centre + Vector3(-0.03, 0.036, 0.0), Vector3(0.027, 0.075, 0.018))
			ink.box(centre + Vector3(-0.011, -0.039, 0.0), Vector3(0.025, 0.1, 0.018),
					Basis(Vector3.BACK, -0.74))


func _stahlhelm() -> void:
	var at := _on_top(1.66, -0.19, 0.025, 0.0)
	_brim(_solid(Service.FIELD_GREY, at), [
		[0.0, 0.04, 0.0], [1.82, -0.025, 0.97], [2.0, -0.07, 1.0], [2.01, 0.02, 1.0],
		[1.83, 0.19, 0.34], [1.8, 0.32, 0.1], [1.76, 0.57, 0.0], [1.65, 0.84, 0.0],
		[1.46, 1.08, 0.0], [1.19, 1.25, 0.0], [0.86, 1.35, 0.0], [0.43, 1.41, 0.0],
		[0.0, 1.43, 0.0],
	], _skirt)
	_brim(_solid(Service.FIELD_GREEN, at, BARE), [
		[1.94, -0.09, 1.0], [2.03, -0.08, 1.0], [2.04, -0.02, 1.0], [2.0, 0.03, 1.0],
	], _skirt)
	for side: float in SIDES:
		var out := _level(1.15 * side)
		var aim := _frame(out + Vector3.UP * 0.45, Vector3.UP)
		_lug(at * Transform3D(aim, out * 1.71 + Vector3.UP * 0.68))
		for angle: float in [0.83, 2.45]:
			var rivet := _level(angle * side)
			_stud(at * Transform3D(_frame(rivet, Vector3.UP), rivet * 1.8 + Vector3.UP * 0.335),
					0.083, "#505e51", Service.FIELD_GREY)


func _skirt(angle: float) -> Vector2:
	return Vector2(0.16, -0.51) * smoothstep(0.58, 1.2, absf(angle))


func _lug(at: Transform3D) -> void:
	_solid(Service.FIELD_GREY, at, FINE).lathe([
		[0.16, -0.085], [0.16, 0.055], [0.12, 0.08], [0.12, 0.21], [0.075, 0.21],
		[0.075, 0.1],
	], 12)
	_solid(BLACK, at, BARE).lathe([[0.08, 0.16], [0.0, 0.16]], 12)


func _adrian() -> void:
	var at := _on_top(1.63, -0.15, 0.0, 0.0)
	var blue := _solid(Service.HORIZON, at)
	blue.lathe([
		[0.0, 0.0], [1.64, 0.0], [1.63, 0.25], [1.54, 0.54], [1.36, 0.84],
		[1.08, 1.07], [0.76, 1.2], [0.41, 1.28], [0.0, 1.31],
	], AROUND)
	_brim(blue, [
		[1.22, 0.03, 0.0], [1.78, -0.01, 1.0], [1.82, 0.08, 1.0],
		[1.76, 0.105, 0.92], [1.59, 0.145, 0.0],
	], _twin_peaks)
	_solid(Service.SLATE, at, FINE).lathe([
		[1.59, 0.1], [1.68, 0.15], [1.67, 0.24], [1.56, 0.26],
	], AROUND)
	_comb(at)
	_grenade(at * Transform3D(Basis(Vector3.RIGHT, 0.485), Vector3(0.0, 0.61, -1.56)))
	for side: float in SIDES:
		var out := _level(side * 1.35)
		_stud(at * Transform3D(_frame(out, Vector3.UP), out * 1.615 + Vector3.UP * 0.34),
				0.079, Service.SLATE, Service.HORIZON)


func _comb(at: Transform3D) -> void:
	var ridge := at * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-0.12, 0.0, 0.0))
	var profile := [
		[-1.49, 0.58], [-1.35, 0.92], [-1.14, 1.18], [-0.76, 1.4], [-0.23, 1.54],
		[0.26, 1.57], [0.83, 1.49], [1.27, 1.29], [1.57, 1.00], [1.62, 0.83],
		[1.48, 0.48], [1.15, 0.85], [0.62, 1.05], [0.0, 1.14], [-0.8, 1.04],
	]
	_stamp(_solid("#5680a0", ridge, FINE), profile, 0.0, 0.24)
	var air := _solid(Service.SLATE, at, BARE)
	for side: float in SIDES:
		for i in range(-1, 3):
			var z := i * 0.33
			var turn := Basis(Vector3.RIGHT, 0.4 * z)
			air.blob(Vector3(0.12 * side, 1.38 - z * z * 0.22, z),
					Vector3(0.025, 0.04, 0.11), 8, 4, turn)


func _grenade(at: Transform3D) -> void:
	var relief := _solid("#adc3d0", at, BADGE)
	relief.blob(Vector3(0.0, -0.11, 0.0), Vector3(0.205, 0.205, 0.085), 16, 6)
	_stamp(relief, [
		[-0.11, 0.045], [-0.23, 0.31], [-0.095, 0.215], [-0.025, 0.425], [0.059, 0.23],
		[0.21, 0.36], [0.13, 0.18], [0.215, 0.21], [0.1, 0.045],
	])
	_solid(Service.SLATE, at, BADGE).box(Vector3(0.0, 0.061, -0.061), Vector3(0.265, 0.065, 0.04))


func _brodie() -> void:
	var at := _on_top(1.58, -0.22, 0.028, 0.0, -0.065)
	var pressed := _solid(Service.KHAKI, at)
	pressed.lathe([
		[0.0, 0.0], [1.2, 0.0], [2.27, -0.14], [2.28, -0.045], [1.68, 0.08],
		[1.59, 0.13], [1.53, 0.34], [1.38, 0.56], [1.16, 0.73], [0.82, 0.88],
		[0.5, 0.97], [0.18, 1.01], [0.0, 1.01],
	], AROUND)
	var binding := _solid(Service.KHAKI_SHADE, at, BARE)
	binding.lathe([
		[2.22, -0.14], [2.26, -0.165], [2.31, -0.145], [2.32, -0.085], [2.28, -0.04],
		[2.23, -0.037],
	], AROUND)
	_stud(at.translated_local(Vector3.UP * 1.01), 0.12, Service.KHAKI_SHADE, Service.KHAKI)
	for side: float in SIDES:
		var rivet := at.translated_local(Vector3(1.89 * side, 0.038, 0.0))
		_stud(rivet, 0.068, Service.KHAKI_SHADE, Service.KHAKI)


func _officer_cap() -> void:
	var hat := _peaked_cap(Service.DRESS_BLUE, Service.SCARLET)
	_rosette(hat * Transform3D(Basis(Vector3.RIGHT, -0.28), Vector3(0.0, 0.75, -1.77)))


func _rosette(at: Transform3D) -> void:
	_disc(at, BRONZE, 0.301, 0.051, BADGE, 0.117)
	_disc(at, BRASS, 0.286, 0.079)
	_disc(at, LEATHER, 0.194, 0.103)
	_disc(at, GILT, 0.131, 0.126)
	var wire := _solid(GILT, at, BADGE)
	for i in 16:
		var turn := Basis(Vector3.FORWARD, TAU * i / 16)
		var spot := turn * Vector3(0.0, 0.234, -0.105)
		wire.blob(spot, Vector3(0.024, 0.043, 0.025), 6, 4, turn)


func _combat_helmet() -> void:
	var at := _combat_shell([])
	var goggles := at * Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(0.0, 0.59, -1.88))
	_solid(Service.WEBBING, at, FINE).lathe([
		[1.76, 0.32], [1.95, 0.35], [1.92, 0.53], [1.83, 0.75], [1.59, 0.73],
	], AROUND)
	_goggles(goggles)


func _camo_helmet() -> void:
	var at := _combat_shell(WOODLAND)
	_night_mount(at * Transform3D(Basis(Vector3.RIGHT, 0.39), Vector3(0.0, 0.52, -1.90)))


func _desert_helmet() -> void:
	var at := _combat_shell(DESERT)
	_brim(_solid(SAND, at, FINE), [
		[1.86, 0.18, 0.9], [1.99, 0.2, 0.86], [1.955, 0.38, 0.61], [1.86, 0.39, 0.6],
	], _ear_cut)
	for side: float in SIDES:
		_scrim(at, side * PI * 0.15)
		_scrim(at, side * PI * 0.85)
	_lamp(at * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(2.055, 0.22, -0.46)))


func _scrim(at: Transform3D, angle: float) -> void:
	var path := []
	var cut := _ear_cut(angle)
	for step: Array in DOME.slice(2):
		var out: Vector3 = _level(angle) * (step[0] + cut.x * step[2])
		var point: Vector3 = out + Vector3.UP * (step[1] + cut.y * step[2])
		path.append(point + _shell_normal(point) * 0.025)
	_solid("#745534", at, BARE).pipe(path, 0.054, 6)


func _lamp(at: Transform3D) -> void:
	var casing := _solid("#383733", at, FINE)
	casing.box(Vector3(-0.155, -0.14, 0.0), Vector3(0.36, 0.43, 0.32))
	casing.lathe([
		[0.0, -0.58], [0.144, -0.58], [0.15, -0.02], [0.213, 0.07],
		[0.213, 0.29], [0.17, 0.29], [0.17, 0.23],
	], 16)
	_solid(SAND, at, BARE).lathe([[0.222, 0.09], [0.222, 0.185]], 16)
	_solid("#b0dded", at, BARE).lathe([[0.18, 0.235], [0.0, 0.28]], 16)


func _combat_shell(pattern: Array) -> Transform3D:
	var at := _on_top(1.74, -0.23, 0.03, 0.0)
	var shell := _solid(Service.OLIVE, at) if pattern.is_empty() else Solid.new()
	_brim(shell, DOME, _ear_cut)
	if not pattern.is_empty():
		_camouflage(shell, _shell_normal, pattern, at)
	_brim(_solid("#594635" if pattern == DESERT else "#343b31", at), [
		[0.0, 0.09, 0.0], [1.78, -0.045, 1.0], [1.94, -0.03, 1.0],
		[1.99, 0.035, 1.0], [1.98, 0.13, 0.94], [1.9, 0.145, 0.88],
	], _ear_cut)
	for side: float in SIDES:
		_side_rail(at, side, SAND if pattern == DESERT else Service.WEBBING)
	return at


func _side_rail(at: Transform3D, side: float, colour: String) -> void:
	var rail := _solid(colour, at, FINE)
	var holes := _solid(BLACK, at, BARE)
	for i in range(-3, 4):
		var angle := side * (PI * 0.5 + i * 0.175)
		var out := _level(angle)
		var turn := Basis(Vector3.UP, -angle)
		var centre := out * 2.015 + Vector3.UP * (0.01 + 0.019 * i * i)
		rail.box(centre, Vector3(0.39, 0.256, 0.15), turn)
		if absi(i) < 3:
			holes.box(centre + out * 0.08, Vector3(0.218, 0.092, 0.04), turn)
		else:
			_stud(at * Transform3D(_frame(out, Vector3.UP), centre + out * 0.065),
					0.083, colour, BLACK)


func _night_mount(at: Transform3D) -> void:
	var plate := _solid(Service.WEBBING, at, FINE)
	_stamp(plate, [
		[-0.44, -0.34], [0.44, -0.34], [0.44, -0.22], [0.15, 0.38],
		[-0.15, 0.38], [-0.44, -0.22],
	], 0.24, 0.11)
	var rim := _solid("#2b302b", at, FINE)
	rim.box(Vector3(0.0, -0.04, -0.125), Vector3(0.43, 0.46, 0.12))
	_solid("#131718", at, BARE).box(Vector3(0.0, -0.04, -0.19), Vector3(0.29, 0.28, 0.034))
	var steel := _solid("#b7b6a1", at, BARE)
	steel.box(Vector3(0.0, 0.09, -0.21), Vector3(0.32, 0.055, 0.035))
	steel.blob(Vector3(0.0, 0.285, -0.11), Vector3(0.055, 0.055, 0.025), 8, 4)
	for side: float in SIDES:
		steel.blob(Vector3(0.331 * side, -0.225, -0.09), Vector3(0.05, 0.05, 0.025), 8, 4)


func _goggles(at: Transform3D) -> void:
	var rubber := _solid("#30332a", at, FINE)
	_stamp(rubber, [
		[-1.05, -0.21], [-0.95, -0.395], [-0.29, -0.395], [0.0, -0.21], [0.29, -0.395],
		[0.95, -0.395], [1.05, -0.21], [1.05, 0.2], [0.88, 0.37], [-0.88, 0.37],
		[-1.05, 0.2],
	], 0.28, 0.17)
	var glass := at.translated_local(Vector3.FORWARD * 0.213)
	_stamp(_solid("#a74d1c", glass, BARE), [
		[-0.93, -0.16], [-0.85, -0.29], [-0.32, -0.29], [-0.13, -0.1], [0.13, -0.1],
		[0.32, -0.29], [0.85, -0.29], [0.93, -0.16], [0.93, 0.14], [0.78, 0.26],
		[0.0, 0.26], [-0.78, 0.26], [-0.93, 0.14],
	], 0.28)
	var glare := _solid("#ffbf55", at.translated_local(Vector3.FORWARD * 0.273), BARE)
	_stamp(glare, [[-0.8, 0.1], [-0.54, 0.1], [-0.27, -0.185], [-0.52, -0.185]], 0.28, 0.012)
	_stamp(glare, [[0.23, 0.17], [0.77, 0.15], [0.86, 0.04], [0.37, 0.04]], 0.28, 0.012)


# A pointed wicker frame with two lengths of cloth folded and tied across the sides.
func _kabalak() -> void:
	var hat := _on_top(1.54, -0.14, 0.081)
	_brim(_solid("#b79865", hat), [
		[0.0, 0.0, 0.0], [1.43, 0.0, 0.92], [1.56, -0.04, 1.0], [1.59, 0.11, 1.0],
		[1.52, 0.43, 0.76], [1.35, 0.78, 0.43], [1.13, 1.07, 0.17], [0.72, 1.35, 0.0],
		[0.42, 1.51, 0.0], [0.16, 1.59, 0.0], [0.0, 1.6, 0.0],
	], _sunshield)
	_brim(_solid("#715b3e", hat, BARE), [
		[1.54, -0.067, 1.0], [1.6, -0.044, 1.0], [1.61, 0.012, 1.0], [1.58, 0.051, 1.0],
	], _sunshield)
	for i in 6:
		_rib(hat, TAU * i / 6)
	_swath(hat, -1.0, "#a78958")
	_swath(hat, 1.0, "#d4bb91")
	_stud(hat.translated_local(Vector3.UP * 1.575), 0.156, "#796044", "#b59a66")


func _sunshield(angle: float) -> Vector2:
	var end := pow(absf(cos(angle)), 3.0)
	return Vector2(0.46, -0.23) * end


func _rib(hat: Transform3D, angle: float) -> void:
	var seam := _solid("#998054", hat, BARE)
	var out := _level(angle)
	var path := [out * 1.13 + Vector3.UP * 1.077, out * 0.72 + Vector3.UP * 1.351,
			out * 0.42 + Vector3.UP * 1.519, out * 0.131 + Vector3.UP * 1.601]
	seam.tube(path, [0.023, 0.02, 0.02, 0.016], 5)


func _swath(hat: Transform3D, side: float, tone: String) -> void:
	var rows := []
	for cut: Vector2 in [Vector2(0.0, -0.195), Vector2(0.032, 0.013), Vector2(0.26, 0.039),
			Vector2(0.423, 0.038), Vector2(0.476, 0.022), Vector2(0.503, -0.185)]:
		var row := PackedVector3Array()
		for i in AROUND:
			var a := TAU * i / AROUND
			var y := 0.336 + cut.x + side * (sin(a + 0.534) * 0.207 + 0.097)
			var width := 1.685 - 0.383 * y * y + cut.y + 0.048 * side
			var brim := _sunshield(a) * (1.064 - 0.759 * y)
			row.append(_level(a) * (width + brim.x) + Vector3.UP * (y + brim.y))
		rows.append(row)
	_solid(tone, hat, FINE).grid(rows.slice(0, 4), Vector3.ZERO, 2.0 * Vector3.UP, true)
	_solid("#80623f", hat, BARE).grid(rows.slice(3), Vector3.ZERO, Vector3.UP * 2.0, true)


func _field_cap() -> void:
	var hat := _on_top(1.495, -0.091, 0.024, 0.0, -0.063)
	_short_peak(hat, BLACK)
	_brim(_solid("#899ca7", hat), [
		[0.0, 0.0, 0.0], [1.49, 0.0, 0.0], [1.5, 0.76, 0.0], [1.442, 1.164, 0.91],
		[1.464, 1.29, 1.0], [1.39, 1.342, 1.0], [1.026, 1.348, 0.83], [0.0, 1.25, 0.0],
	], _cap_lift)
	_brim(_solid("#738691", hat, FINE), [
		[1.36, 0.01, 0.0], [1.558, 0.0, 0.0], [1.579, 0.31, 0.29], [1.548, 0.827, 1.0],
		[1.405, 0.88, 1.0],
	], _flap)
	_brim(_solid("#536872", hat, BARE), [
		[1.55, 0.775, 0.96], [1.56, 0.824, 1.0], [1.516, 0.854, 1.0],
	], _flap)
	_solid("#495b66", hat, BARE).tube([Vector3(0.182, 0.067, -1.55),
			Vector3(0.182, 0.336, -1.568), Vector3(0.173, 0.785, -1.537)],
			[0.017, 0.018, 0.025], 5)
	for y: float in [0.23, 0.552]:
		_disc(hat.translated_local(Vector3(0.0, y, -1.555)), BRONZE, 0.113, 0.064, FINE)
		_disc(hat.translated_local(Vector3(0.0, y, -1.555)), BRASS, 0.089, 0.09, BARE)
	var badge := hat * Transform3D(Basis(Vector3.RIGHT, 0.087), Vector3(0.0, 1.16, -1.46))
	_disc(badge, BRONZE, 0.291, 0.065, BADGE, 0.12)
	_disc(badge, BRASS, 0.269, 0.086)
	_disc(badge, BLACK, 0.204, 0.107)
	_monogram(badge.translated_local(Vector3.FORWARD * 0.128), "FJI", GILT)


func _flap(angle: float) -> Vector2:
	return Vector2(0.0, 0.385) * smoothstep(0.17, 1.4, absf(angle))


func _short_peak(hat: Transform3D, tone: String) -> void:
	_brim(_solid(tone, hat), [
		[1.2, 0.006, 0.0], [1.46, -0.052, 1.0], [1.488, 0.01, 1.0],
		[1.49, 0.059, 0.812], [1.48, 0.113, 0.0],
	], _peak)


func _visor_cap() -> void:
	var hat := _on_top(1.493, -0.1, 0.03, 0.0, 0.06)
	_short_peak(hat, "#3f3421")
	_solid("#68673d", hat).lathe([
		[0.0, 0.0], [1.515, 0.0], [1.534, 0.061], [1.51, 0.486], [1.445, 0.6],
	], AROUND)
	_brim(_solid("#898754", hat), [
		[1.42, 0.542, 0.0], [1.59, 0.577, 0.35], [1.742, 0.663, 0.745],
		[1.814, 0.852, 1.0], [1.79, 0.942, 1.0], [1.39, 1.019, 0.75],
		[0.75, 1.046, 0.37], [0.0, 1.015, 0.0],
	], _slouch)
	_brim(_solid("#575b33", hat, BARE), [
		[1.817, 0.849, 1.0], [1.82, 0.903, 1.0], [1.79, 0.925, 1.0],
	], _slouch)
	var badge := hat * Transform3D(Basis.from_scale(Vector3(0.74, 1.0, 1.0)),
			Vector3(0.0, 0.28, -1.52))
	_disc(badge, "#f4f0d4", 0.253, 0.062)
	_disc(badge, BLACK, 0.211, 0.084)
	_disc(badge, "#ec941e", 0.16, 0.107)
	_disc(badge, BLACK, 0.083, 0.128)


func _slouch(angle: float) -> Vector2:
	return Vector2(0.1 * sin(angle), 0.15 * cos(angle) + 0.067 * sin(angle * 3.0))


func _campaign_hat() -> void:
	var hat := _on_top(1.285, -0.183, 0.01, 0.0, 0.042)
	var felt := _solid("#886b41", hat)
	felt.lathe([
		[0.0, 0.0], [2.31, -0.05], [2.38, -0.018], [2.38, 0.033], [2.31, 0.072],
		[1.37, 0.116], [1.352, 0.452],
	], AROUND)
	_brim(felt, [
		[1.352, 0.45, 0.0], [1.28, 0.643, 0.072], [1.169, 0.925, 0.31],
		[1.054, 1.201, 0.73], [0.912, 1.48, 1.0], [0.682, 1.681, 0.92],
		[0.533, 1.812, 0.74], [0.337, 1.886, 0.446], [0.142, 1.919, 0.193],
		[0.0, 1.95, 0.0],
	], _crease)
	_solid("#4a3927", hat, BARE).lathe([[1.36, 0.114], [1.374, 0.411], [1.334, 0.44]], AROUND)
	for i in 4:
		var turn := Basis(Vector3.UP, PI * i * 0.5)
		var axis := turn * Basis(Vector3.RIGHT, 0.4)
		var ring := hat * Transform3D(axis, turn * Vector3(0.0, 0.74, -1.237))
		_disc(ring, "#473422", 0.073, 0.042, BARE)
		_disc(ring, BLACK, 0.047, 0.064, BARE)
	_hat_cord(hat)


func _crease(angle: float) -> Vector2:
	var dent := pow(sin(2.0 * angle), 2.0)
	return Vector2(-0.416, -0.047) * dent


func _hat_cord(hat: Transform3D) -> void:
	var ends := _solid("#78bde3", hat, FINE)
	for y: float in [0.175, 0.26]:
		ends.lathe([[1.361, y - 0.04], [1.427, y - 0.034], [1.433, y + 0.033],
				[1.366, y + 0.056]], AROUND)
	for side: float in SIDES:
		var tip := Vector3(0.503 * side, 0.17, -1.773)
		ends.tube([Vector3(0.033 * side, 0.221, -1.409), Vector3(0.21 * side, 0.194, -1.664),
				tip], [0.067, 0.043, 0.056], 8)
		var turn := Basis(Vector3.UP, 0.96 * side)
		ends.blob(tip, Vector3(0.09, 0.09, 0.166), 10, 5, turn)
		_solid("#385a83", hat, BARE).blob(tip + turn.z * 0.103, Vector3(0.085, 0.085, 0.049),
				10, 4, turn)
	ends.blob(Vector3(0.0, 0.226, -1.441), Vector3(0.136, 0.117, 0.11))


func _m1_helmet() -> void:
	var hat := _on_top(1.769, -0.27, 0.036, 0.0, -0.041)
	_brim(_solid("#60663e", hat), [
		[0.0, 0.106, 0.0], [1.74, -0.054, 1.0], [1.968, -0.046, 1.0],
		[1.943, 0.058, 1.0], [1.878, 0.183, 0.6], [1.814, 0.439, 0.196],
		[1.792, 0.767, 0.03], [1.694, 1.147, 0.0], [1.53, 1.418, 0.0],
		[1.235, 1.603, 0.0], [0.931, 1.722, 0.0], [0.479, 1.788, 0.0], [0.0, 1.816, 0.0],
	], _rolled_rim)
	_brim(_solid("#343825", hat, BARE), [
		[1.929, -0.081, 1.0], [1.998, -0.065, 1.0], [1.993, 0.008, 1.0],
		[1.934, 0.043, 1.0],
	], _rolled_rim)
	_brim(_solid("#704d2c", hat, FINE), [
		[1.778, 0.072, 0.75], [1.953, 0.121, 0.7], [1.919, 0.249, 0.53],
		[1.789, 0.281, 0.47],
	], _rolled_rim)
	var buckle := hat * Transform3D(Basis(Vector3.UP, 0.39), Vector3(-0.777, 0.372, -1.856))
	_solid("#ada585", buckle, BARE).box(Vector3.ZERO, Vector3(0.346, 0.232, 0.078))
	_solid("#463523", buckle, BARE).box(Vector3.FORWARD * 0.044, Vector3(0.21, 0.129, 0.071))


func _rolled_rim(angle: float) -> Vector2:
	var front := pow(maxf(cos(angle), 0.0), 3.0)
	var lift := 0.349 * (1.0 - smoothstep(0.0, 1.601, absf(angle)))
	return Vector2(0.19 * front, lift - 0.178)


func _mk2_helmet() -> void:
	var hat := _on_top(1.59, -0.206, 0.032, 0.0, 0.054)
	var shell := [
		[0.0, 0.0], [1.33, -0.051], [2.17, -0.146], [2.236, -0.152], [2.247, -0.081],
		[2.151, -0.031], [1.799, 0.028], [1.623, 0.104], [1.581, 0.211], [1.542, 0.402],
		[1.416, 0.674], [1.22, 0.845], [0.951, 0.97], [0.676, 1.043],
		[0.391, 1.092], [0.211, 1.101], [0.0, 1.113],
	]
	_solid("#505533", hat).lathe(shell, AROUND)
	_solid("#343622", hat, BARE).lathe([
		[2.195, -0.174], [2.267, -0.156], [2.268, -0.089], [2.199, -0.043],
	], AROUND)
	_stud(hat.translated_local(Vector3.UP * 1.11), 0.109, "#49492c", "#706d46")
	for side: float in SIDES:
		_netting(hat, shell.slice(3, -1), side)


func _netting(hat: Transform3D, profile: Array, side: float) -> void:
	var cord := _solid("#93885b" if side < 0.0 else "#817952", hat, BARE)
	var count := 16
	for i in count:
		var along := TAU * i / count
		var path := []
		for j in profile.size():
			var shift := side * (j - 3) * 0.071
			var out := _level(along + shift)
			path.append(out * (profile[j][0] + 0.021) + Vector3.UP * (profile[j][1] + 0.021))
		cord.pipe(path, 0.026, 4)
