# Turns a countryball's state into the moments worth a sound: jumps, landings, water, strokes.
extends RefCounted

const Services := preload("res://src/core/services.gd")
const JUMP := "jump"
const LAND := "land"
const WATER_ENTER := "water_enter"
const WATER_EXIT := "water_exit"
const SWIM := "swim"
# Leaving the floor rising at least this fast is a jump; slower is walking off an edge.
const JUMP_RISE := 0.3
const SHORTEST_FALL := 0.12
const LONGEST_FALL := 2.0
const WATER_REST := 0.5
const SWIMMING_PACE := 1.5
const STROKE_SECONDS := 0.75
const FAST_STROKE_SECONDS := 0.5

var _known := false
var _on_floor := false
var _swimming := false
var _airborne := 0.0
var _dry_or_wet_for := WATER_REST
var _stroke := 0.0


# Forgets the state, so that whatever comes next makes no sound: after a teleport, say.
func reset() -> void:
	_known = false


# The events since the step before, as [name, strength from 0 to 1]. state is the session's
# state bits; rise and pace are speeds away from the ground and along it, in metres a second.
func step(state: int, rise: float, pace: float, delta: float) -> Array:
	var on_floor := state & Services.ON_FLOOR != 0
	var swimming := state & Services.SWIMMING != 0
	if not _known:
		_adopt(on_floor, swimming)
	var events := _changes(on_floor, swimming, rise)
	if swimming != _swimming:
		_dry_or_wet_for = 0.0
	_dry_or_wet_for += delta
	_airborne = 0.0 if on_floor or swimming else _airborne + delta
	_on_floor = on_floor
	_swimming = swimming
	if _strokes(swimming and pace > SWIMMING_PACE, state & Services.RUNNING != 0, delta):
		events.append([SWIM, 1.0])
	return events


func _adopt(on_floor: bool, swimming: bool) -> void:
	_known = true
	_on_floor = on_floor
	_swimming = swimming
	_airborne = 0.0
	_dry_or_wet_for = WATER_REST


func _changes(on_floor: bool, swimming: bool, rise: float) -> Array:
	if swimming != _swimming:
		if _dry_or_wet_for < WATER_REST:
			return []
		return [[WATER_ENTER, _fall_strength()]] if swimming else [[WATER_EXIT, 1.0]]
	if swimming or on_floor == _on_floor:
		return []
	if not on_floor:
		return [[JUMP, 1.0]] if rise > JUMP_RISE else []
	return [[LAND, _fall_strength()]] if _airborne >= SHORTEST_FALL else []


# A longer fall lands harder.
func _fall_strength() -> float:
	return smoothstep(SHORTEST_FALL, LONGEST_FALL, _airborne)


func _strokes(moving: bool, running: bool, delta: float) -> bool:
	var period := FAST_STROKE_SECONDS if running else STROKE_SECONDS
	if not moving:
		_stroke = period * 0.5
		return false
	_stroke += delta
	if _stroke < period:
		return false
	_stroke = 0.0
	return true
