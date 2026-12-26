# Keeps the store in step with the server and carries the builder's requests there.
extends Node

signal replied(ref: int)

const Store := preload("res://plugins/build/store.gd")
const Parts := preload("res://plugins/build/parts.gd")
const PAGE := "parts?after=%d"
const ACCEPTED := "accepted"
const REFUSED := "refused"
const MOST_PAGES := 4096
const LARGEST_LIMIT := 1000000
const RETRY_SECONDS := 3.0
const CATCH_UP_SECONDS := 3.0
const ANSWER_SECONDS := 10.0
const MESSAGES_PER_SECOND := 20.0
const MESSAGE_BURST := 20.0
# The share of the server's own budget of changes this client lets itself spend.
const HEADROOM := 0.9
# A frame may be 4096 bytes; this leaves room for the envelope around a request's list.
const LIST_BYTES := 3500
const DEFAULT_LIMITS := {
	"max_parts": 2000,
	"max_parts_per_builder": 500,
	"change_burst": 2400,
	"changes_per_second": 240,
}
const NO_ANSWER := "The server did not answer."
const NOT_CONNECTED := "You are not connected."
const UNSOUND := "That change holds a number that is not sound."

var store := Store.new()

var _api: RefCounted
var _queue := []
var _waiting := {}
var _replies := {}
var _next_ref := 1
var _allowance := MESSAGE_BURST
var _budget := 0.0
var _is_reading := false
var _must_read_again := false


func start(api: RefCounted) -> void:
	_api = api
	store.limits = DEFAULT_LIMITS.duplicate()
	api.received.connect(_on_received)
	store.out_of_step.connect(read)
	Game.entered.connect(_on_entered)
	Game.ended.connect(_on_ended)
	read()


# Reads every part from the server's pages, again and again until it holds together.
func read() -> void:
	if _is_reading:
		_must_read_again = true
		return
	_is_reading = true
	while not await _read_once() or _must_read_again:
		_must_read_again = false
		await get_tree().create_timer(RETRY_SECONDS).timeout
	_is_reading = false
	_budget = store.limits["change_burst"] * HEADROOM


# Sends one request and waits for its answer: {ok, ids, reason}. cost is the number of parts
# it changes.
func ask(message: String, data: Dictionary, cost: int) -> Dictionary:
	if not Game.in_world:
		return _refusal(NOT_CONNECTED)
	if not _is_sound(data):
		return _refusal(UNSOUND)
	var ref := _next_ref
	_next_ref = _next_ref % Parts.LARGEST_ID + 1
	data["ref"] = ref
	_queue.append([ref, message, data, cost])
	while not _replies.has(ref):
		await replied
	var reply: Dictionary = _replies[ref]
	_replies.erase(ref)
	return reply


# Splits a list into runs that each fit one frame and hold at most `most` entries.
static func batches(items: Array, most: int) -> Array:
	var runs := []
	var run := []
	var bytes := 0
	for item: Variant in items:
		var size := JSON.stringify(item).to_utf8_buffer().size() + 1
		if not run.is_empty() and (run.size() >= most or bytes + size > LIST_BYTES):
			runs.append(run)
			run = []
			bytes = 0
		run.append(item)
		bytes += size
	if not run.is_empty():
		runs.append(run)
	return runs


func _process(delta: float) -> void:
	var limits := store.limits
	_allowance = minf(_allowance + delta * MESSAGES_PER_SECOND, MESSAGE_BURST)
	var burst: float = limits["change_burst"] * HEADROOM
	_budget = minf(_budget + delta * limits["changes_per_second"] * HEADROOM, burst)
	while not _queue.is_empty() and _allowance >= 1.0:
		var cost: int = _queue[0][3]
		if cost > _budget and _budget < burst:
			break
		_send(_queue.pop_front())
	_time_out(delta)


func _send(request: Array) -> void:
	_allowance -= 1.0
	_budget -= request[3]
	_waiting[request[0]] = 0.0
	_api.send(request[1], request[2])


func _time_out(delta: float) -> void:
	for ref: int in _waiting.keys():
		_waiting[ref] += delta
		if _waiting[ref] > ANSWER_SECONDS:
			_answer(ref, _refusal(NO_ANSWER))


func _answer(ref: int, reply: Dictionary) -> void:
	_waiting.erase(ref)
	_replies[ref] = reply
	replied.emit(ref)


static func _refusal(reason: String) -> Dictionary:
	return {"ok": false, "ids": [], "reason": reason}


func _read_once() -> bool:
	store.begin_reading()
	var after := 0
	for page_number in MOST_PAGES:
		var reply: Dictionary = await _api.fetch(PAGE % after)
		var last := _take_page(reply)
		if last < 0:
			return false
		if last == 0 or last <= after:
			return await _catch_up()
		after = last
	return false


# Hands one page to the store. Returns the id to read on from, 0 after the last page, or -1
# when the page is not what the server should send.
func _take_page(reply: Dictionary) -> int:
	var page: Dictionary = reply["data"]
	var stamp := Parts.whole(page.get("rev"), 0, Parts.LARGEST_REVISION)
	var parts: Variant = page.get("parts")
	if reply["code"] != 200 or stamp < 0 or not parts is Array or not page.get("more") is bool:
		return -1
	store.add_page(stamp, parts)
	_take_limits(page.get("limits"))
	if not page["more"] or parts.is_empty() or not parts[-1] is Dictionary:
		return 0
	return maxi(Parts.whole(parts[-1].get("id"), 1, Parts.LARGEST_ID), 0)


func _take_limits(told: Variant) -> void:
	if not told is Dictionary:
		return
	for key: String in DEFAULT_LIMITS:
		var value := Parts.whole(told.get(key), 1, LARGEST_LIMIT)
		if value > 0:
			store.limits[key] = value


# The last changes the pages already hold may still be on their way over the socket.
func _catch_up() -> bool:
	var waited := 0.0
	while not store.finish_reading():
		if waited > CATCH_UP_SECONDS:
			return false
		await get_tree().process_frame
		waited += get_process_delta_time()
	return true


func _on_received(message: String, data: Dictionary) -> void:
	var ref := Parts.whole(data.get("ref"), 0, Parts.LARGEST_ID)
	if message == ACCEPTED and _waiting.has(ref):
		var ids: Variant = data.get("ids")
		ids = ids if ids is Array else []
		_answer(ref, {"ok": true, "ids": ids.map(_as_id), "reason": ""})
	elif message == REFUSED and _waiting.has(ref):
		_answer(ref, _refusal(str(data.get("reason", ""))))
	elif message != ACCEPTED and message != REFUSED:
		store.receive(message, data)


static func _as_id(value: Variant) -> int:
	return Parts.whole(value, 1, Parts.LARGEST_ID)


func _on_entered(_welcome: Dictionary) -> void:
	read()


# Nothing asked before the connection was lost will be answered.
func _on_ended(_reason: String) -> void:
	for request: Array in _queue:
		_waiting[request[0]] = 0.0
	_queue.clear()
	for ref: int in _waiting.keys():
		_answer(ref, _refusal(NOT_CONNECTED))


# A number that is not finite cannot be written as JSON, and the server drops whoever sends one.
static func _is_sound(value: Variant) -> bool:
	if value is float:
		return is_finite(value)
	if value is Dictionary:
		return value.values().all(_is_sound)
	if value is Array:
		return value.all(_is_sound)
	return true
