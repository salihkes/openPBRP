# The world audio bus: carries open-air sounds and muffles them when the camera goes under water.
extends RefCounted

const BUS := &"World"
const MASTER := &"Master"
const OPEN_HZ := 18000.0
const UNDERWATER_HZ := 480.0
const FULL_DEPTH := 0.45
const EASE_RATE := 8.0
const ACTIVE_FLOOR := 0.005

static var _submersion := 0.0


# Creates the World bus with its low-pass filter when missing, and returns its name.
static func ensure() -> StringName:
	if AudioServer.get_bus_index(BUS) < 0:
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_send(index, MASTER)
		var low_pass := AudioEffectLowPassFilter.new()
		low_pass.cutoff_hz = OPEN_HZ
		AudioServer.add_bus_effect(index, low_pass)
		AudioServer.set_bus_effect_enabled(index, 0, false)
	return BUS


# depth is metres of water above the listener; <= 0 means open air.
static func set_underwater(depth: float, delta: float) -> void:
	var index := AudioServer.get_bus_index(ensure())
	var target := smoothstep(0.0, FULL_DEPTH, depth) if depth > 0.0 else 0.0
	var rate := 1.0 - exp(-maxf(delta, 0.0) * EASE_RATE)
	_submersion = lerpf(_submersion, target, rate)
	_apply(index)


static func reset() -> void:
	_submersion = 0.0
	var index := AudioServer.get_bus_index(BUS)
	if index >= 0:
		_apply(index)


static func _apply(index: int) -> void:
	var active := _submersion >= ACTIVE_FLOOR
	AudioServer.set_bus_effect_enabled(index, 0, active)
	if not active:
		return
	var filter := AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter
	if filter != null:
		filter.cutoff_hz = OPEN_HZ * pow(UNDERWATER_HZ / OPEN_HZ, _submersion)
