# Makes the builder's changes: shown at once, asked of the server, undone when it refuses.
extends RefCounted

signal refused(reason: String)
# A change, an undo or a redo has been answered in full.
signal settled
signal request_answered

const Parts := preload("res://plugins/build/parts.gd")
const Sync := preload("res://plugins/build/sync.gd")
const History := preload("res://plugins/build/history.gd")
const Selection := preload("res://plugins/build/selection.gd")
const MOST := {"create": 12, "transform": 32, "style": 32, "light": 24, "delete": 256}
const LIST_OF := {
	"create": "parts", "transform": "items", "style": "items", "light": "items", "delete": "ids",
}

var history := History.new()

var _sync: Sync
var _selection: Selection
var _next_draft := -1
var _under_way := 0


func _init(sync: Sync, selection: Selection) -> void:
	_sync = sync
	_selection = selection


func is_busy() -> bool:
	return _under_way > 0


# An id for a part the server has not been told of; it is renamed once the server names it.
func draft_id() -> int:
	_next_draft -= 1
	return _next_draft


# Makes parts what `after` says (id to part, or null to delete) and remembers `before`.
func commit(before: Dictionary, after: Dictionary) -> void:
	var record := {"before": before, "after": after}
	history.add(record)
	if not await _apply(after, before, record):
		history.drop(record)


func undo() -> void:
	if is_busy() or not history.can_undo():
		return
	var record := history.undo()
	await _apply(record["before"], record["after"], record)


func redo() -> void:
	if is_busy() or not history.can_redo():
		return
	var record := history.redo()
	await _apply(record["after"], record["before"], record)


# Tells the server where dragged parts are for now; nothing is remembered and no answer awaited.
func whisper(parts: Array) -> void:
	var items := parts.map(Parts.placement)
	for run: Array in Sync.batches(items, MOST["transform"]):
		_sync.ask("transform", {"items": run}, run.size())


# Brings parts to `targets`. A part that is missing is made again only when `others` (the
# record's opposite side) says this record is what removed it. False when all was refused.
func _apply(targets: Dictionary, others: Dictionary, record: Dictionary) -> bool:
	var requests := _requests(_plan(targets, others))
	var outcome := {"left": requests.size(), "refused": 0, "reason": ""}
	_under_way += 1
	for request: Dictionary in requests:
		for id: int in request["ids"]:
			_sync.store.hold(id, targets[id] if targets[id] != null else {})
		_ask(request, outcome, record)
	while outcome["left"] > 0:
		await request_answered
	_under_way -= 1
	if outcome["refused"] > 0:
		refused.emit(outcome["reason"])
	settled.emit()
	return requests.is_empty() or outcome["refused"] < requests.size()


func _ask(request: Dictionary, outcome: Dictionary, record: Dictionary) -> void:
	var data := {LIST_OF[request["message"]]: request["list"]}
	var reply: Dictionary = await _sync.ask(request["message"], data, request["ids"].size())
	if not reply["ok"]:
		outcome["refused"] += 1
		outcome["reason"] = reply["reason"]
	elif request["message"] == "create":
		_adopt_made(request["ids"], reply["ids"], record)
	for id: int in request["ids"]:
		_sync.store.release(id)
	outcome["left"] -= 1
	request_answered.emit()


# The server named the parts it made; everything that knew them by another id follows.
func _adopt_made(asked: Array, made: Array, record: Dictionary) -> void:
	for i in mini(asked.size(), made.size()):
		if made[i] <= 0:
			continue
		History.rename_in(record, asked[i], made[i])
		history.rename(asked[i], made[i])
		_selection.rename(asked[i], made[i])


# Sorts what must happen by request: lists of ids to delete and of parts to make or alter.
func _plan(targets: Dictionary, others: Dictionary) -> Dictionary:
	var plan := {"create": [], "delete": [], "transform": [], "style": [], "light": []}
	for id: int in targets:
		_plan_part(plan, id, targets[id], others.get(id))
	return plan


# other is what the record's opposite side holds for the part.
func _plan_part(plan: Dictionary, id: int, target: Variant, other: Variant) -> void:
	var now: Dictionary = _sync.store.confirmed(id)
	if target == null and not now.is_empty():
		plan["delete"].append(id)
	elif target != null and now.is_empty() and other == null:
		plan["create"].append(target)
	elif target != null and not now.is_empty():
		_plan_alteration(plan, now, target)


static func _plan_alteration(plan: Dictionary, now: Dictionary, target: Dictionary) -> void:
	if not Parts.same_placement(now, target):
		plan["transform"].append(target)
	if not Parts.same_finish(now, target):
		plan["style"].append(target)
	if not Parts.same_light(now, target):
		plan["light"].append(target)


# One entry per frame to send: its message, its list as the server reads it, and the ids it holds.
static func _requests(plan: Dictionary) -> Array:
	var encoders := {
		"create": Parts.to_new, "transform": Parts.placement, "style": Parts.finish,
		"light": Parts.lamp,
	}
	var requests := []
	for message: String in plan:
		var entries: Array = plan[message]
		var encode: Callable = encoders.get(message, Callable())
		for run: Array in _runs(entries, encode, MOST[message]):
			requests.append({
				"message": message,
				"ids": run.map(func(entry): return entry if entry is int else entry["id"]),
				"list": run.map(func(entry): return entry if entry is int else encode.call(entry)),
			})
	return requests


# Runs of entries whose encoded forms fit one frame each.
static func _runs(entries: Array, encode: Callable, most: int) -> Array:
	var sizes := entries.map(func(entry): return entry if entry is int else encode.call(entry))
	var runs := []
	var at := 0
	for encoded: Array in Sync.batches(sizes, most):
		runs.append(entries.slice(at, at + encoded.size()))
		at += encoded.size()
	return runs
