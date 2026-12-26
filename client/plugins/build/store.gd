# The parts as the server confirmed them, and the builder's previews shown in their place.
extends RefCounted

# What is shown for a part changed: it appeared, altered or went.
signal changed(id: int)
# Everything may have changed.
signal reset
# A change went missing; whoever feeds the store must read the pages again.
signal out_of_step
# One change from the server made parts; at is where the first of them stands. Parts read
# from the pages are not announced.
signal made(at: Vector3)
# One change from the server removed parts; at is where the first of them stood, or null
# when every part went at once.
signal unmade(at: Variant)

const Parts := preload("res://plugins/build/parts.gd")
const NOT_READ := -1
const HIDDEN := {}

var revision := NOT_READ
var limits := {}

var _confirmed := {}
var _previews := {}
var _holds := {}
var _reading := false
var _pages := []
var _oldest_page := NOT_READ
var _newest_page := NOT_READ
var _kept := []


# The part as it should be drawn, or {} when there is none or it is hidden.
func part(id: int) -> Dictionary:
	return _previews.get(id, _confirmed.get(id, HIDDEN))


func confirmed(id: int) -> Dictionary:
	return _confirmed.get(id, HIDDEN)


# Every id that may have something to draw.
func ids() -> Array:
	var all := _confirmed.keys()
	for id: int in _previews:
		if not _confirmed.has(id):
			all.append(id)
	return all


func count() -> int:
	return _confirmed.size()


func owned_by(owner: String) -> int:
	var owned := 0
	for held: Dictionary in _confirmed.values():
		owned += int(held["owner"] == owner)
	return owned


# Shows shown in place of what the server confirmed for id, until every hold is released.
# {} hides the part. A negative id is a part the server has not been told of yet.
func hold(id: int, shown: Dictionary) -> void:
	_holds[id] = _holds.get(id, 0) + 1
	show(id, shown)


# Replaces what a held part shows.
func show(id: int, shown: Dictionary) -> void:
	if _holds.has(id):
		_previews[id] = shown
		changed.emit(id)


func release(id: int) -> void:
	if not _holds.has(id):
		return
	_holds[id] -= 1
	if _holds[id] > 0:
		return
	_holds.erase(id)
	_previews.erase(id)
	changed.emit(id)


func is_held(id: int) -> bool:
	return _holds.has(id)


# Starts reading the pages of parts; changes that arrive meanwhile are kept for finish_reading.
func begin_reading() -> void:
	_reading = true
	_pages = []
	_oldest_page = NOT_READ
	_newest_page = NOT_READ
	_kept = []


func add_page(page_revision: int, parts: Array) -> void:
	if _oldest_page == NOT_READ or page_revision < _oldest_page:
		_oldest_page = page_revision
	_newest_page = maxi(_newest_page, page_revision)
	_pages.append_array(parts)


# Adopts the pages read, then applies in order the kept changes newer than the oldest page.
# False while a change the pages tell of has not arrived: call again, or read the pages again.
func finish_reading() -> bool:
	_kept.sort_custom(func(a, b): return a[0] < b[0])
	var newer := _kept.filter(func(entry): return entry[0] > _oldest_page)
	if newer.size() < _newest_page - _oldest_page:
		return false
	for i in newer.size():
		if newer[i][0] != _oldest_page + 1 + i:
			return false
	_confirmed = {}
	for data: Variant in _pages:
		_adopt(Parts.from_wire(data))
	revision = _oldest_page
	for entry: Array in newer:
		_apply(entry[1], entry[2])
		revision = entry[0]
	_reading = false
	_pages = []
	_kept = []
	reset.emit()
	return true


# Takes one change the server announced.
func receive(message: String, data: Dictionary) -> void:
	var stamp := Parts.whole(data.get("rev"), 0, Parts.LARGEST_REVISION)
	if stamp < 0:
		return
	if _reading:
		_keep(stamp, message, data)
	elif stamp == revision + 1:
		revision = stamp
		var stood_at: Variant = _first_place(_listed(data.get("ids")))
		var touched := _apply(message, data)
		for id: int in touched:
			changed.emit(id)
		_announce(message, touched, stood_at)
	elif stamp > revision:
		out_of_step.emit()


# Where the first of the listed parts that exists stands, or null when none does.
func _first_place(listed: Array) -> Variant:
	for entry: Variant in listed:
		var held: Dictionary = _confirmed.get(Parts.whole(entry, 1, Parts.LARGEST_ID), HIDDEN)
		if not held.is_empty():
			return held["at"]
	return null


func _announce(message: String, touched: Array, stood_at: Variant) -> void:
	if message == "created" and _first_place(touched) != null:
		made.emit(_first_place(touched))
	elif message == "deleted" and stood_at != null:
		unmade.emit(stood_at)
	elif message == "wiped" and not touched.is_empty():
		unmade.emit(null)


# Duplicates of a kept change are dropped.
func _keep(stamp: int, message: String, data: Dictionary) -> void:
	if not _kept.any(func(entry): return entry[0] == stamp):
		_kept.append([stamp, message, data])


func _adopt_wire(data: Variant) -> int:
	return _adopt(Parts.from_wire(data))


func _adopt(held: Dictionary) -> int:
	if held.is_empty():
		return 0
	_confirmed[held["id"]] = held
	return held["id"]


# Returns the ids the change touched.
func _apply(message: String, data: Dictionary) -> Array:
	var touched := []
	match message:
		"created":
			touched = _listed(data.get("parts")).map(_adopt_wire)
		"transformed":
			touched = _overwrite(data.get("items"), Parts.placement_from_wire)
		"styled":
			touched = _overwrite(data.get("items"), Parts.finish_from_wire)
		"lit":
			touched = _overwrite(data.get("items"), _light_field)
		"deleted":
			touched = _listed(data.get("ids")).map(_forget)
		"wiped":
			touched = _confirmed.keys()
			_confirmed = {}
	return touched


static func _listed(data: Variant) -> Array:
	return data if data is Array else []


static func _light_field(item: Dictionary) -> Dictionary:
	var light := Parts.light_from_wire(item.get("light"))
	return {} if light.is_empty() else {"light": light}


func _overwrite(items: Variant, read: Callable) -> Array:
	var touched := []
	for item: Variant in _listed(items):
		var id := Parts.whole(item.get("id") if item is Dictionary else null, 1, Parts.LARGEST_ID)
		var fields: Dictionary = read.call(item) if _confirmed.has(id) else {}
		if fields.is_empty():
			continue
		var held: Dictionary = _confirmed[id].duplicate()
		held.merge(fields, true)
		_confirmed[id] = held
		touched.append(id)
	return touched


func _forget(data: Variant) -> int:
	var id := Parts.whole(data, 1, Parts.LARGEST_ID)
	_confirmed.erase(id)
	return id
