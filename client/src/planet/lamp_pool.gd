# Engine lights at the lamps nearest the things that only engine lights can light.
extends RefCounted

# A visitor from another game is drawn by that game's own shaders, which know nothing of the
# lamps' texture. Each is lit by the lamps nearest it, chosen the same way in both games.
const Lamps := preload("res://src/planet/lamps.gd")
const PlanetSpace := preload("res://src/core/planet_space.gd")
## The render layer the pool's lights shine on, and no other light of the map does.
const LAYER := 1 << 11
## The most lamps that light one thing, and the most lights the pool holds. The web's engine
## must be allowed as many to a mesh and in view: a server that asks for every lamp says so.
const MOST_EACH := 32
const MOST := 56

## The node whose own space is the planet's frame; the lights are its children.
var home: Node3D

# Instance id -> [the thing, how far it reaches].
var _followed := {}
# Lamp -> its light, and the lights at rest.
var _lit := {}
var _spare: Array[OmniLight3D] = []


func follow(body: Node3D, radius: float) -> void:
	_followed[body.get_instance_id()] = [body, radius]
	var drawn := body.find_children("*", "VisualInstance3D", true, false)
	if body is VisualInstance3D:
		drawn.append(body)
	for instance: VisualInstance3D in drawn:
		if not instance is Light3D:
			instance.layers |= LAYER


func forget(body: Node3D) -> void:
	_followed.erase(body.get_instance_id())


func clear() -> void:
	_followed.clear()
	put_out()


# Frees every light: the next light() makes those wanted anew, as lamps are then made.
func put_out() -> void:
	for light: OmniLight3D in _lit.values() + _spare:
		if is_instance_valid(light):
			light.queue_free()
	_lit.clear()
	_spare.clear()


# Puts the lights at the lamps chosen for the things followed. fades is whether each fades far
# from the viewer as its lamp was made to.
func light(fades: bool) -> void:
	if _followed.is_empty() and _lit.is_empty():
		return
	if not is_instance_valid(home) or not home.is_inside_tree():
		return
	var wanted := _chosen()
	for lamp: int in _lit.keys():
		if not wanted.has(lamp):
			_lit[lamp].visible = false
			_spare.append(_lit[lamp])
			_lit.erase(lamp)
	for lamp: int in wanted:
		if not _lit.has(lamp):
			_lit[lamp] = _light_at(lamp, fades)


# The lamps to light: each thing's nearest, and all the nearest before any second nearest, so
# a full pool still lights every thing by what is nearest it.
func _chosen() -> Dictionary:
	var rows := _reached()
	var wanted := {}
	for i in MOST_EACH * rows.size():
		@warning_ignore("integer_division")
		var near: Array = rows[i % rows.size()][1]
		@warning_ignore("integer_division")
		var rank := i / rows.size()
		if rank < near.size() and wanted.size() < MOST:
			wanted[near[rank][2]] = true
	return wanted


# Each thing shown with the lamps that reach it, nearest first: [order, lamps]. Things go in
# one order wherever the choice is made, by where they stand.
func _reached() -> Array:
	var rows := []
	for id: int in _followed.keys():
		# A thing freed since is no Node3D any more: it is asked after before it is held as one.
		var held: Variant = _followed[id][0]
		if not is_instance_valid(held):
			_followed.erase(id)
			continue
		var body: Node3D = held
		if body.is_inside_tree() and body.is_visible_in_tree():
			var at := home.to_local(body.global_position)
			rows.append([at.dot(Lamps.ORDER), Lamps.near(at, _followed[id][1])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return rows


func _light_at(lamp: int, fades: bool) -> OmniLight3D:
	var light: OmniLight3D = _spare.pop_back() if not _spare.is_empty() else null
	if light == null:
		light = OmniLight3D.new()
		light.light_cull_mask = LAYER
		home.add_child(light, false, Node.INTERNAL_MODE_BACK)
	var made := Lamps.made(lamp)
	var unit := PlanetSpace.unit(home)
	light.position = made[0]
	light.omni_range = made[1] * unit
	light.light_color = made[2]
	light.omni_attenuation = made[4]
	# The engine dims by distance in the scene's units: see PlanetSpace.fit_lights.
	light.light_energy = made[3] * pow(unit, made[4])
	light.light_specular = made[5]
	light.distance_fade_enabled = fades and made[6]
	light.distance_fade_begin = made[7]
	light.distance_fade_length = made[8]
	light.visible = true
	return light
