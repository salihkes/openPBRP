# Times the script work of each frame: from the frame's first signal to the last node's _process.
extends Node

var costs_msec := PackedFloat32Array()

var _started := 0


func _ready() -> void:
	process_priority = 1 << 30
	get_tree().process_frame.connect(func() -> void: _started = Time.get_ticks_usec())


func _process(_delta: float) -> void:
	costs_msec.append((Time.get_ticks_usec() - _started) / 1000.0)


# Mean, 99th percentile and worst frame since the last call.
func summary() -> String:
	var sorted := Array(costs_msec)
	costs_msec = PackedFloat32Array()
	sorted.sort()
	if sorted.is_empty():
		return "no frames"
	var total := 0.0
	for cost: float in sorted:
		total += cost
	return "script time per frame mean %.2f ms, 99th percentile %.2f ms, worst %.2f ms" % [
		total / sorted.size(), sorted[int(sorted.size() * 0.99)], sorted[-1]]
