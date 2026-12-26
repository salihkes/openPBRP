# Watches a builder build as a plain player: every part arrives, no tools, no way to change any.
extends SceneTree

const Harness := preload("res://tests/build/harness.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const Wire := preload("res://tests/build/wire.gd")
const Moves := preload("res://plugins/build/moves.gd")
const Units := preload("res://plugins/build/units.gd")
const Cues := preload("res://plugins/build/cues.gd")
const FakeSounds := preload("res://tests/build/fake_sounds.gd")
const WAIT_SECONDS := 170.0
const REFUSAL := "Only builders may build."
const WORLD_LAYER := 1
const STEP_ASIDE := Vector2(0.5, 1.0)
const STEP_SECONDS := 1.2
# Where the camera stands to look at the parts: metres south of them and above them.
const VIEW_BACK := 5.0
const VIEW_UP := 1.6
const CHECKS := 14

var run: Harness
var check: RefCounted
var api: RefCounted
var store: RefCounted
var refusals := []
var revisions := []
# Stands in for the game's sounds, so the run is silent and what would have played is known.
var ear := FakeSounds.new()


# Run with -- --server=URL --name=ACCOUNT --state=FILE; run_build.gd writes FILE when done.
func _initialize() -> void:
	run = Harness.new(self)
	check = run.check
	if not await run.enter(Harness.argument("name")):
		quit(1)
		return
	api = run.plugin.api
	store = run.plugin.sync.store
	run.plugin.cues.sounds = ear
	_step_aside()
	_check_no_tools()
	store.changed.connect(func(_id): revisions.append(store.revision))
	var state := await _wait_for_the_builder()
	print("RUN %d parts after %d changes" % [store.count(), revisions.size()])
	_check_same_as_the_builder(state)
	_check_what_was_heard()
	await _check_no_changes_allowed()
	await _check_colliders()
	_face_the_build()
	await run.frames(30)
	await run.capture("visitor_view")
	run.finish("run_watch", CHECKS)


# Walks a few steps ahead and to the right so the two players do not stand in each other.
func _step_aside() -> void:
	api.player.set_move_override(STEP_ASIDE, false, false)
	create_timer(STEP_SECONDS).timeout.connect(api.player.clear_move_override)


# Looks at the parts from a few metres south of them. Only this client's camera goes there:
# the server would not believe a jump of the player.
func _face_the_build() -> void:
	var middle := Vector3.ZERO
	for id: int in store.ids():
		middle += store.confirmed(id)["at"]
	middle /= maxf(store.count(), 1.0)
	var frame := Units.frame(middle)
	var eye := middle + frame.z * VIEW_BACK + frame.y * VIEW_UP
	api.camera_rig.set_active(false)
	api.camera_rig.camera.look_at_from_position(eye, middle, frame.y)


func _check_no_tools() -> void:
	check.ok(run.plugin.editor == null, "a player gets no build mode")
	var docks: Array = api.interface.get_children().filter(_is_of_the_tools)
	check.ok(docks.is_empty(), "nothing of the building tools is on a player's screen")


static func _is_of_the_tools(control: Node) -> bool:
	var script: Script = control.get_script()
	return script != null and script.resource_path.contains("plugins/build")


func _wait_for_the_builder() -> Dictionary:
	var path := Harness.argument("state")
	var waited := 0.0
	while not FileAccess.file_exists(path) and waited < WAIT_SECONDS:
		await process_frame
		waited += root.get_process_delta_time()
	await run.frames(60)
	check.ok(FileAccess.file_exists(path), "the builder finished in time")
	return JsonFile.read(path)


func _check_same_as_the_builder(state: Dictionary) -> void:
	check.ok(not state.is_empty() and state.size() == store.count(),
			"the player holds as many parts as the builder (%d)" % store.count())
	var different := state.keys().filter(func(id): return _seen(int(id)) != state[id])
	check.ok(different.is_empty(), "every part is the same on both screens (not %s)" % [different])
	var in_step := true
	for i in range(1, revisions.size()):
		var step: int = revisions[i] - revisions[i - 1]
		in_step = in_step and step >= 0 and step <= 1
	check.ok(in_step and revisions.size() > 20, "the changes arrived one revision after another")


# A part as this client holds it, in the form the builder wrote its own.
func _seen(id: int) -> Variant:
	var part: Dictionary = store.confirmed(id)
	if part.is_empty():
		return []
	return JSON.parse_string(JSON.stringify(Harness.described(part)))


# The builder made five parts, cloned one, deleted the clone and brought it back.
func _check_what_was_heard() -> void:
	check.ok(ear.count(Cues.PLACE) == 7 and ear.count(Cues.DELETE) == 1,
			"a player hears the builder's parts being made (7) and removed (1)")
	check.ok(ear.played.all(func(call): return call[1] is Vector3), "each at the place it happened")
	var others := ear.count(Cues.SELECT) + ear.count(Cues.TOOL)
	check.ok(others == 0, "and nothing of the builder's selecting or tools")


# Asks for every kind of change, in frames the server accepts as well-formed.
func _check_no_changes_allowed() -> void:
	api.received.connect(_note_refusal)
	var before: int = store.count()
	var target: int = store.ids()[0]
	var described := Wire.part(1)
	described.erase("id")
	described.erase("owner")
	api.send("create", {"ref": 1, "parts": [described]})
	api.send("transform", {"ref": 2, "items": [Wire.placement(target, 30.0)]})
	api.send("style", {"ref": 3, "items": [Wire.finish(target, [0, 0, 0])]})
	api.send("light", {"ref": 4, "items": [Wire.lamp(target, "point")]})
	api.send("delete", {"ref": 5, "ids": [target]})
	await run.frames(90)
	check.ok(refusals == [REFUSAL, REFUSAL, REFUSAL, REFUSAL, REFUSAL],
			"all five kinds of change are refused")
	check.ok(store.count() == before and not store.confirmed(target).is_empty(),
			"and nothing changed")
	await run.key(KEY_Z)
	await run.key(KEY_J)
	await run.click(run.screen_point(store.confirmed(target)["at"]))
	await run.frames(30)
	check.ok(store.count() == before, "keys and clicks build nothing for a player")


func _note_refusal(message: String, data: Dictionary) -> void:
	if message == "refused":
		refusals.append(data["reason"])


# A ray down onto a solid part must stop on it: that is what players stand on.
func _check_colliders() -> void:
	await physics_frame
	await physics_frame
	var solid: Array = store.ids().map(store.confirmed).filter(_is_solid_all_through)
	var stood_on: Array = solid.filter(_has_footing)
	check.ok(not solid.is_empty() and stood_on.size() == solid.size(),
			"%d of %d solid parts can be stood on" % [stood_on.size(), solid.size()])


# A corner wedge has nothing under the middle of its top, where the ray comes down.
static func _is_solid_all_through(part: Dictionary) -> bool:
	return part["collide"] and part["shape"] != "corner"


func _has_footing(part: Dictionary) -> bool:
	var up: Vector3 = part["at"].normalized()
	var reach := Moves.reach(part, up)
	var above: Vector3 = part["at"] + up * (reach + 0.05)
	var query := PhysicsRayQueryParameters3D.create(above, part["at"] - up * reach, WORLD_LAYER)
	var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["position"].distance_to(above) < part["size"].length()
