# Remembers where another player was reported to be and says where to draw them a moment later.
extends RefCounted

const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const DELAY := 0.13
const REPORT_INTERVAL := 0.1
const PAUSE := REPORT_INTERVAL * 2.5
const SNAP_DISTANCE := 12.0
const KEPT := 8
const SOONEST := 0.001

var _samples := []


# when is the local time the report arrived, in seconds. After a pause the player is taken to
# have stood still until one report interval before this one.
func push(when: float, position: Vector3, yaw: float, state: int) -> void:
	if not _samples.is_empty():
		var last: Dictionary = _samples[-1]
		when = maxf(when, last["when"] + SOONEST)
		if when - last["when"] > PAUSE:
			_samples.append(last.merged({"when": when - REPORT_INTERVAL}, true))
	_samples.append({"when": when, "position": position, "yaw": yaw, "state": state})
	while _samples.size() > KEPT:
		_samples.pop_front()


# Where the player is drawn at local time now: {position, facing, state}, or {} before any report.
func at(now: float) -> Dictionary:
	if _samples.is_empty():
		return {}
	var shown := now - DELAY
	for i in range(_samples.size() - 1, 0, -1):
		if shown >= _samples[i - 1]["when"]:
			return _between(_samples[i - 1], _samples[i], shown)
	return _drawn(_samples[0])


# True once the newest report has been reached, so nothing more will change until the next.
func is_settled(now: float) -> bool:
	return _samples.is_empty() or now - DELAY >= _samples[-1]["when"]


static func _drawn(sample: Dictionary) -> Dictionary:
	var position: Vector3 = sample["position"]
	var facing := SurfaceFrame.true_forward(SurfaceFrame.up(Vector3.ZERO, position), sample["yaw"])
	return {"position": position, "facing": facing, "state": sample["state"]}


# Follows the curve of the ground between two reports; a jump too far to walk is not glided over.
static func _between(from: Dictionary, to: Dictionary, shown: float) -> Dictionary:
	var a := _drawn(from)
	var b := _drawn(to)
	var weight := clampf((shown - from["when"]) / (to["when"] - from["when"]), 0.0, 1.0)
	var start: Vector3 = a["position"]
	var end: Vector3 = b["position"]
	if weight >= 1.0 or start.distance_to(end) > SNAP_DISTANCE:
		return b if weight >= 1.0 else a
	var up := SurfaceFrame.up(Vector3.ZERO, start).slerp(SurfaceFrame.up(Vector3.ZERO, end), weight)
	var before := SurfaceFrame.carry(a["facing"], SurfaceFrame.up(Vector3.ZERO, start), up)
	var after := SurfaceFrame.carry(b["facing"], SurfaceFrame.up(Vector3.ZERO, end), up)
	return {
		"position": up * lerpf(start.length(), end.length(), weight),
		"facing": before.rotated(up, before.signed_angle_to(after, up) * weight),
		"state": to["state"],
	}
