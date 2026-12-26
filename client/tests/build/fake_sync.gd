# Stands in for the server in tests: takes requests as the real one does and answers at once.
extends "res://plugins/build/sync.gd"

const MAKER := "Maker"
const REFUSAL := "No."

# Every request asked, as [message, data].
var asked := []
# How many of the next requests to refuse.
var refusals := 0

var _next_id := 100
var _revision := 0


func _init() -> void:
	store.limits = DEFAULT_LIMITS.duplicate()
	store.begin_reading()
	store.add_page(0, [])
	store.finish_reading()


func ask(message: String, data: Dictionary, _cost: int) -> Dictionary:
	var sent: Dictionary = JSON.parse_string(JSON.stringify(data))
	asked.append([message, sent])
	if refusals > 0:
		refusals -= 1
		return {"ok": false, "ids": [], "reason": REFUSAL}
	_revision += 1
	var ids := []
	match message:
		"create":
			ids = sent["parts"].map(_name)
			store.receive("created", {"rev": _revision, "parts": sent["parts"]})
		"transform":
			store.receive("transformed", {"rev": _revision, "items": sent["items"]})
		"style":
			store.receive("styled", {"rev": _revision, "items": sent["items"]})
		"light":
			store.receive("lit", {"rev": _revision, "items": sent["items"]})
		"delete":
			store.receive("deleted", {"rev": _revision, "ids": sent["ids"]})
	return {"ok": true, "ids": ids, "reason": ""}


# Gives a new part its id and its owner, as the server does, and returns the id.
func _name(part: Dictionary) -> int:
	_next_id += 1
	part["id"] = _next_id
	part["owner"] = MAKER
	return _next_id


# A change made by somebody else.
func other_deletes(id: int) -> void:
	_revision += 1
	store.receive("deleted", {"rev": _revision, "ids": [id]})
