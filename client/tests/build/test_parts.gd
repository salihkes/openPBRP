# Tests parts to and from the server's messages, and how requests are cut to fit a frame.
extends SceneTree

const Check := preload("res://tests/support/checks.gd")
const Close := preload("res://tests/build/close.gd")
const Wire := preload("res://tests/build/wire.gd")
const Parts := preload("res://plugins/build/parts.gd")
const Units := preload("res://plugins/build/units.gd")
const SYNC := "res://plugins/build/sync.gd"
const FRAME_BYTES := 4096
const ENVELOPE := (
	'{"t":"plugin","id":"build","name":"transform","data":{"ref":2147483647,"items":%s}}'
)

var check := Check.new()


func _initialize() -> void:
	await process_frame
	_test_round_trip()
	_test_fresh_parts()
	_test_what_is_sent_stays_in_bounds()
	_test_comparisons()
	_test_batches_fit_frames()
	check.finish(self, "test_parts", 125)


func _test_round_trip() -> void:
	var sent := Wire.part(12, {
		"shape": "corner", "p": [100.5, -200.25, 600.125], "q": [0.0, 0.7071068, 0.0, 0.7071068],
		"size": [0.01, 102.4, 3.3], "color": [1, 128, 255], "material": "ice",
		"transparency": 0.25, "reflectance": 1.0, "collide": false, "group": 2147483647,
		"light": {"kind": "spot", "range": 12.0, "brightness": 10.0, "color": [0, 0, 0],
				"angle": 180.0, "face": 5},
	})
	var part := Parts.from_wire(sent)
	check.ok(not part.is_empty(), "a sound part is read")
	check.same(part["id"], 12, "id is a whole number")
	check.ok(part["id"] is int and part["group"] is int and part["light"]["face"] is int,
			"whole numbers are kept as such")
	_near(part["at"], Vector3(100.5, -200.25, 600.125), "position")
	_near(part["turn"].length(), 1.0, "the turn is made a unit", 1.0e-6)
	check.same(part["color"], Color8(1, 128, 255), "colour")
	check.same(part["light"]["color"], Color8(0, 0, 0), "light colour")
	var again := Parts.to_new(part)
	again["id"] = 12
	again["owner"] = "Maker"
	for key: String in sent:
		if not key in ["p", "q", "size"]:
			check.same(again[key], sent[key], "round trip of %s" % key)
	for key: String in ["p", "q", "size"]:
		for i in sent[key].size():
			_near(again[key][i], sent[key][i], "round trip of %s" % key)
	check.same(Parts.placement(part)["id"], 12, "a placement names its part")
	check.same(Parts.finish(part)["group"], 2147483647, "a finish carries the group")
	check.same(Parts.lamp(part)["light"]["kind"], "spot", "a lamp carries the light")
	check.ok(not Parts.to_new(part).has("id") and not Parts.to_new(part).has("owner"),
			"a new part carries no id and no owner")


func _test_fresh_parts() -> void:
	var sizes := {
		"block": Vector3(4, 1, 2), "wedge": Vector3(4, 1, 2), "cylinder": Vector3(2, 2, 2),
		"sphere": Vector3(2, 2, 2), "corner": Vector3(2, 2, 2),
	}
	for shape: String in Parts.SHAPES:
		var part := Parts.fresh(shape, Vector3(0, 0, 640), Quaternion.IDENTITY)
		_near(part["size"] / Units.STUD, sizes[shape], "default size of a %s in studs" % shape)
		check.ok(part["collide"] and part["light"]["kind"] == "none",
				"%s starts solid and unlit" % shape)
		part["id"] = 3
		part["owner"] = "Maker"
		var described := Parts.to_new(part)
		described["id"] = 3
		described["owner"] = "Maker"
		check.same(Parts.from_wire(JSON.parse_string(JSON.stringify(described))), part,
				"a fresh %s survives the trip through JSON" % shape)


# The server drops a player whose frame breaks its limits, so nothing sent may pass them.
func _test_what_is_sent_stays_in_bounds() -> void:
	var part := Parts.fresh("block", Vector3(5000, -5000, 9000), Quaternion(0.3, 0.3, 0.3, 0.3))
	part["size"] = Vector3(0.0, 500.0, 0.0100000001)
	part["transparency"] = 1.7
	part["reflectance"] = -0.2
	part["light"] = {"kind": "spot", "range": 99.0, "brightness": -3.0, "color": Color(2, 2, 2),
			"angle": 720.0, "face": 5}
	var sent := Parts.to_new(part)
	for value: float in sent["size"]:
		check.ok(value >= Parts.SMALLEST_SIDE and value <= Parts.LARGEST_SIDE,
				"size %s in bounds" % value)
	for value: float in sent["p"]:
		check.ok(absf(value) <= Parts.FARTHEST, "position %s in bounds" % value)
	for value: float in sent["q"]:
		check.ok(absf(value) <= 1.0, "turn %s in bounds" % value)
	check.same(sent["transparency"], 1.0, "transparency capped")
	check.same(sent["reflectance"], 0.0, "reflectance floored")
	check.same(sent["light"]["range"], Parts.LONGEST_LIGHT, "light range capped")
	check.same(sent["light"]["brightness"], 0.0, "light brightness floored")
	check.same(sent["light"]["angle"], Parts.WIDEST_LIGHT, "light angle capped")
	check.same(sent["color"], [163, 162, 165], "colours go as whole numbers")
	check.same(sent["light"]["color"], [255, 255, 255], "light colour capped")
	var edge := Parts.fresh("block", Vector3(0, 0, 640), Quaternion.IDENTITY)
	for side: float in [Parts.SMALLEST_SIDE, Parts.LARGEST_SIDE, 0.0100004, 102.39996]:
		edge["size"] = Vector3.ONE * side
		for value: float in Parts.placement(edge)["size"]:
			check.ok(value >= Parts.SMALLEST_SIDE and value <= Parts.LARGEST_SIDE,
					"side %s stays in bounds after rounding" % side)


func _test_comparisons() -> void:
	var a := Parts.from_wire(Wire.part(1))
	var b := Parts.copy(a)
	check.ok(Parts.same_placement(a, b) and Parts.same_finish(a, b) and Parts.same_light(a, b),
			"a copy is the same")
	b["light"]["kind"] = "point"
	check.ok(a["light"]["kind"] == "none", "a copy shares nothing with its original")
	check.ok(not Parts.same_light(a, b) and Parts.same_finish(a, b), "only the light differs")
	b = Parts.copy(a)
	b["size"] = a["size"] + Vector3(0, 0.01, 0)
	check.ok(not Parts.same_placement(a, b), "a resized part is placed differently")
	b = Parts.copy(a)
	b["group"] = 3
	check.ok(not Parts.same_finish(a, b), "a group is part of the finish")


func _test_batches_fit_frames() -> void:
	var sync: Script = load(SYNC)
	var part := Parts.fresh("block", Vector3(-333.33333, 444.44444, -321.98765),
			Quaternion(0.1234567, -0.7654321, 0.3141592, 0.5).normalized())
	part["size"] = Vector3(33.3333, 77.7777, 101.1111)
	var items := []
	for i in 500:
		part["id"] = 2147483000 + i
		items.append(Parts.placement(part))
	var runs: Array = sync.batches(items, 32)
	var total := 0
	for run: Array in runs:
		total += run.size()
		check.ok(run.size() <= 32, "a run holds at most what the message allows")
		var frame := ENVELOPE % JSON.stringify(run)
		check.ok(frame.to_utf8_buffer().size() <= FRAME_BYTES,
				"a run of %d placements fits a frame (%d bytes)" % [run.size(), frame.length()])
	check.same(total, 500, "every item is in a run")
	check.same(sync.batches([], 32), [], "nothing makes no runs")
	check.same(sync.batches([1, 2, 3], 2), [[1, 2], [3]], "runs keep the order")
	var news := []
	for i in 40:
		news.append(Parts.to_new(part))
	for run: Array in sync.batches(news, 12):
		check.ok((ENVELOPE % JSON.stringify(run)).to_utf8_buffer().size() <= FRAME_BYTES,
				"a run of %d new parts fits a frame" % run.size())


func _near(got: Variant, wanted: Variant, what: String, slack := Close.SLACK) -> void:
	Close.near(check, got, wanted, what, slack)
