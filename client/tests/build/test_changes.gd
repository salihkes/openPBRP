# Tests making changes against a stand-in server: previews, refusals, undo and redo.
extends SceneTree

const Check := preload("res://tests/support/checks.gd")
const Close := preload("res://tests/build/close.gd")
const Parts := preload("res://plugins/build/parts.gd")
const Selection := preload("res://plugins/build/selection.gd")
const Cues := preload("res://plugins/build/cues.gd")
const FakeSounds := preload("res://tests/build/fake_sounds.gd")
const FAKE_SYNC := "res://tests/build/fake_sync.gd"
const CHANGES := "res://plugins/build/changes.gd"
const SPOT := Vector3(0, 0, 640)

var check := Check.new()
var sync: Node
var changes: RefCounted
var selection: Selection
var refusals := []


func _initialize() -> void:
	await process_frame
	_test_create_renames_drafts()
	_test_move_undo_redo()
	_test_delete_undo_makes_parts_again()
	_test_a_long_sequence()
	_test_refusal_rolls_back()
	_test_one_commit_many_requests()
	_test_no_change_no_request()
	_test_undo_skips_what_others_deleted()
	_test_large_changes_are_cut_into_frames()
	_test_sounds_follow_what_the_server_confirmed()
	sync.free()
	check.finish(self, "test_changes", 70)


func _fresh() -> void:
	if sync != null:
		sync.free()
	sync = load(FAKE_SYNC).new()
	selection = Selection.new()
	changes = load(CHANGES).new(sync, selection)
	refusals = []
	changes.refused.connect(func(reason): refusals.append(reason))


# Creates count blocks side by side and returns their ids.
func _make(count: int) -> Array:
	var before := {}
	var after := {}
	for i in count:
		var part := Parts.fresh("block", SPOT + Vector3(i, 0, 0), Quaternion.IDENTITY)
		part["id"] = changes.draft_id()
		part["owner"] = "Maker"
		before[part["id"]] = null
		after[part["id"]] = part
	selection.replace(after.keys())
	changes.commit(before, after)
	return selection.ids.duplicate()


func _move(ids: Array, offset: Vector3) -> void:
	var before := {}
	var after := {}
	for id: int in ids:
		before[id] = sync.store.part(id)
		after[id] = Parts.copy(before[id])
		after[id]["at"] += offset
	changes.commit(before, after)


func _at(id: int) -> Vector3:
	return sync.store.part(id)["at"]


func _test_create_renames_drafts() -> void:
	_fresh()
	var ids := _make(2)
	check.same(ids, [101, 102], "the selection follows drafts to the ids the server gave")
	check.same(sync.store.count(), 2, "both parts exist")
	check.same(sync.store.ids().size(), 2, "and no draft is left showing")
	check.same(sync.asked.size(), 1, "one request made them")
	check.ok(changes.history.can_undo(), "making parts can be undone")
	changes.undo()
	check.same(sync.store.count(), 0, "undo deletes them")
	check.same(sync.asked[-1][0], "delete", "by a delete request")
	changes.redo()
	check.same(sync.store.count(), 2, "redo makes them again")
	check.ok(sync.store.part(101).is_empty() and not sync.store.part(103).is_empty(),
			"under the new ids the server gave")
	changes.undo()
	check.same(sync.store.count(), 0, "and undo knows them by their new ids")


func _test_move_undo_redo() -> void:
	_fresh()
	var ids := _make(1)
	_move(ids, Vector3(0.2, 0, 0))
	_move(ids, Vector3(0, 0.4, 0))
	_near(_at(ids[0]), SPOT + Vector3(0.2, 0.4, 0), "two moves add up")
	changes.undo()
	_near(_at(ids[0]), SPOT + Vector3(0.2, 0, 0), "undo takes back the last")
	changes.undo()
	_near(_at(ids[0]), SPOT, "undo again takes back the first")
	changes.redo()
	changes.redo()
	_near(_at(ids[0]), SPOT + Vector3(0.2, 0.4, 0), "redo twice brings both back")
	check.ok(not changes.history.can_redo(), "nothing more to redo")
	changes.redo()
	_near(_at(ids[0]), SPOT + Vector3(0.2, 0.4, 0), "redo with nothing to redo changes nothing")
	changes.undo()
	_move(ids, Vector3(0, 0, 1))
	check.ok(not changes.history.can_redo(), "a new change drops what was undone")
	_near(_at(ids[0]), SPOT + Vector3(0.2, 0, 1), "and applies on top")


func _delete(ids: Array) -> void:
	var before := {}
	var after := {}
	for id: int in ids:
		before[id] = sync.store.part(id)
		after[id] = null
	selection.clear()
	changes.commit(before, after)


func _test_delete_undo_makes_parts_again() -> void:
	_fresh()
	var ids := _make(2)
	_move(ids, Vector3(0, 1, 0))
	_delete(ids)
	check.same(sync.store.count(), 0, "deleted")
	changes.undo()
	check.same(sync.store.count(), 2, "undo makes the deleted parts again")
	var again: Array = sync.store.ids()
	again.sort()
	check.same(again, [103, 104], "under new ids")
	_near(_at(103), SPOT + Vector3(0, 1, 0), "where they were")
	changes.undo()
	_near(_at(103), SPOT, "the move before the delete now undoes on the new ids")
	_near(_at(104), SPOT + Vector3(1, 0, 0), "for each of them")
	changes.undo()
	check.same(sync.store.count(), 0, "and the creation before that")
	changes.redo()
	changes.redo()
	changes.redo()
	check.same(sync.store.count(), 0, "redoing all three ends with them deleted again")
	changes.undo()
	check.same(sync.store.count(), 2, "and one undo brings them back once more")


func _test_a_long_sequence() -> void:
	_fresh()
	var ids := _make(3)
	for step in 12:
		_move([ids[step % 3]], Vector3(0.2, 0, 0))
	for step in 12:
		changes.undo()
	for id: int in ids:
		_near(_at(id).x, SPOT.x + float(ids.find(id)), "twelve undos return part %d" % id)
	for step in 7:
		changes.redo()
	_near(_at(ids[0]).x, SPOT.x + 0.6, "seven redos: the first part moved three times")
	_near(_at(ids[1]).x, SPOT.x + 1.4, "the second twice")
	_near(_at(ids[2]).x, SPOT.x + 2.4, "the third twice")
	check.same(refusals, [], "nothing was refused on the way")


func _test_refusal_rolls_back() -> void:
	_fresh()
	var ids := _make(1)
	sync.refusals = 1
	_move(ids, Vector3(5, 0, 0))
	_near(_at(ids[0]), SPOT, "a refused move is taken back")
	check.ok(not sync.store.is_held(ids[0]), "and its preview released")
	check.same(refusals, ["No."], "the builder is told why")
	changes.undo()
	check.same(sync.store.count(), 0,
			"a refused change is not in the history: undo takes the creation")
	_fresh()
	sync.refusals = 1
	var drafts := _make(2)
	check.same(sync.store.ids(), [], "a refused creation leaves no draft showing")
	check.ok(not changes.history.can_undo(), "nor a step to undo")
	check.same(drafts.size(), 2, "the drafts were selected meanwhile")


func _test_one_commit_many_requests() -> void:
	_fresh()
	var ids := _make(1)
	var before := {ids[0]: sync.store.part(ids[0])}
	var after := {ids[0]: Parts.copy(before[ids[0]])}
	after[ids[0]]["at"] += Vector3(0, 0, 1)
	after[ids[0]]["color"] = Color8(255, 0, 0)
	after[ids[0]]["light"]["kind"] = "point"
	sync.asked.clear()
	changes.commit(before, after)
	var messages: Array = sync.asked.map(func(entry): return entry[0])
	messages.sort()
	check.same(messages, ["light", "style", "transform"], "each kind of change is its own request")
	check.same(sync.store.part(ids[0])["color"], Color8(255, 0, 0), "painted")
	check.same(sync.store.part(ids[0])["light"]["kind"], "point", "lit")
	changes.undo()
	check.same(sync.store.part(ids[0])["color"], Parts.DEFAULT_COLOR,
			"one undo takes all of it back")
	check.same(sync.store.part(ids[0])["light"]["kind"], "none", "the light too")
	_near(_at(ids[0]), SPOT, "and the move")


func _test_no_change_no_request() -> void:
	_fresh()
	var ids := _make(1)
	sync.asked.clear()
	var same := {ids[0]: sync.store.part(ids[0])}
	changes.commit(same, {ids[0]: Parts.copy(same[ids[0]])})
	check.same(sync.asked, [], "a change that changes nothing asks nothing")


func _test_undo_skips_what_others_deleted() -> void:
	_fresh()
	var ids := _make(2)
	_move(ids, Vector3(0, 2, 0))
	sync.other_deletes(ids[0])
	sync.asked.clear()
	changes.undo()
	check.same(sync.store.count(), 1, "undoing a move does not bring back a part someone deleted")
	_near(_at(ids[1]), SPOT + Vector3(1, 0, 0), "the part that is left moves back")
	check.same(sync.asked.size(), 1, "with one request")


func _test_large_changes_are_cut_into_frames() -> void:
	_fresh()
	var ids := _make(100)
	check.same(sync.store.count(), 100, "a hundred parts made")
	check.same(sync.asked.size(), 9, "twelve to a request")
	sync.asked.clear()
	_move(ids, Vector3(0, 0.2, 0))
	check.ok(sync.asked.size() >= 4, "a hundred moves take several requests")
	for entry: Array in sync.asked:
		check.ok(JSON.stringify(entry[1]).length() < 3700, "each within a frame")
	_near(_at(ids[99]), SPOT + Vector3(99, 0.2, 0), "the last part moved")
	sync.asked.clear()
	_delete(ids)
	check.same(sync.asked.size(), 1, "a hundred deletions fit one request")
	changes.undo()
	check.same(sync.store.count(), 100, "undo makes all hundred again")


# The stand-in server answers at once, so each request falls into the same run of changes.
func _test_sounds_follow_what_the_server_confirmed() -> void:
	_fresh()
	var sounds := FakeSounds.new()
	var clock := [0]
	var cues := Cues.new(sounds, sync.store, func(): return clock[0])
	var ids := _make(100)
	check.same(sync.asked.size(), 9, "a hundred parts are asked for in nine requests")
	check.same(sounds.played, [[Cues.PLACE, SPOT]], "and are heard once, at the first of them")
	clock[0] += 1000
	_move(ids, Vector3(0, 0.2, 0))
	check.same(sounds.played.size(), 1, "moving them makes no sound")
	_delete(ids)
	check.same(sounds.count(Cues.DELETE), 1, "deleting all hundred is heard once")
	check.same(sounds.played[-1][1], SPOT + Vector3(0, 0.2, 0), "where the first of them stood")
	clock[0] += 1000
	changes.undo()
	check.same(sounds.count(Cues.PLACE), 2, "undoing the deletion makes them again, heard once")
	clock[0] += 1000
	sync.refusals = 1
	_make(1)
	check.same(sounds.count(Cues.PLACE), 2, "a refused creation makes no sound")
	clock[0] += 1000
	sync.other_deletes(sync.store.ids()[0])
	check.same(sounds.count(Cues.DELETE), 2, "another player's deletion is heard too")
	check.ok(sounds.count(Cues.SELECT) == 0 and sounds.count(Cues.TOOL) == 0 and cues != null,
			"changes alone never play the selecting or tool sounds")
	sounds.free()


func _near(got: Variant, wanted: Variant, what: String, slack := Close.SLACK) -> void:
	Close.near(check, got, wanted, what, slack)
