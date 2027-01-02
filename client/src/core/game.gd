# The player's visit to the world: who is here, what was said, and what we tell the server.
extends Node

signal entered(welcome: Dictionary)
signal ended(reason: String)
signal player_joined(player: Dictionary)
signal player_left(id: int)
signal players_moved(rows: Array)
signal chat_received(id: int, speaker: String, text: String)
signal look_changed(id: int, look: Dictionary)
signal notice_received(text: String, kind: String)
signal teleported(position: Vector3, yaw: float)
signal window_opened(window: String)
signal plugin_received(id: String, message: String, data: Dictionary)

const Build := preload("res://src/core/build.gd")
const Services := preload("res://src/core/services.gd")
const SOCKET_PATH := "/ws"
const MOVE_INTERVAL := 0.1
const PING_INTERVAL := 20.0
const MOVE_EPSILON := 0.01
const ON_FLOOR := Services.ON_FLOOR
const RUNNING := Services.RUNNING
const SWIMMING := Services.SWIMMING
const IN_VR := Services.IN_VR

var me := {}
var players := {}
var catalog := {}
var plugins := []
# The plugins among them this server will not let a player stay without.
var required_plugins := []
# The places this server lets players go to: {id, title} each; empty where there is only home.
var locations := []
var body := ""
var weather_seed := 0
var in_world := false

var _clock_offset := 0.0
var _kick_reason := ""
var _since_move := 0.0
var _since_ping := 0.0
var _last_move := []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Net.socket_closed.connect(_on_socket_closed)
	Net.on("welcome", _on_welcome)
	Net.on("join", _on_join)
	Net.on("leave", _on_leave)
	Net.on("moves", _on_moves)
	Net.on("said", func(frame): chat_received.emit(int(frame["id"]), frame["name"], frame["text"]))
	Net.on("looked", _on_looked)
	Net.on("notice", _on_notice)
	Net.on("teleport", func(frame): teleported.emit(to_vector(frame["p"]), frame["yaw"]))
	Net.on("open", func(frame): window_opened.emit(frame["window"]))
	Net.on("pong", func(frame): _set_clock(frame["clock"]))
	Net.on("plugin", func(frame): plugin_received.emit(frame["id"], frame["name"], frame["data"]))


func _process(delta: float) -> void:
	_since_move += delta
	_since_ping += delta
	if in_world and _since_ping >= PING_INTERVAL:
		_since_ping = 0.0
		Net.send("ping", {"n": 0})


func enter() -> void:
	_kick_reason = ""
	Net.open_socket(SOCKET_PATH + Build.query())


func leave() -> void:
	Net.close_socket()


# Seconds since 1970 as the server counts them, so every client sees the same sky.
func clock() -> float:
	return Time.get_unix_time_from_system() + _clock_offset


func say(text: String) -> void:
	text = text.strip_edges()
	if text != "":
		Net.send("chat", {"text": text})


func wear(look: Dictionary) -> void:
	Net.send("look", {"look": look})


func send_plugin(id: String, message: String, data: Dictionary) -> void:
	Net.send("plugin", {"id": id, "name": message, "data": data})


func report_move(position: Vector3, yaw: float, state: int) -> void:
	if _since_move < MOVE_INTERVAL:
		return
	var row := [position, yaw, state]
	if _same_move(row):
		return
	_since_move = 0.0
	_last_move = row
	Net.send("move", {"p": [position.x, position.y, position.z], "yaw": yaw, "s": int(state)})


static func to_vector(triple: Array) -> Vector3:
	return Vector3(triple[0], triple[1], triple[2])


func _same_move(row: Array) -> bool:
	if _last_move.is_empty():
		return false
	var still: bool = (row[0] as Vector3).distance_to(_last_move[0]) < MOVE_EPSILON
	return still and is_equal_approx(row[1], _last_move[1]) and row[2] == _last_move[2]


func _set_clock(server_clock: float) -> void:
	_clock_offset = server_clock - Time.get_unix_time_from_system()


func _adopt(player: Dictionary) -> Dictionary:
	player["id"] = int(player["id"])
	player["p"] = to_vector(player["p"])
	players[player["id"]] = player
	return player


func _on_welcome(frame: Dictionary) -> void:
	players.clear()
	_set_clock(frame["clock"])
	body = frame["body"]
	weather_seed = int(frame["seed"])
	catalog = frame["catalog"]
	plugins = frame.get("plugins", [])
	required_plugins = frame.get("required", [])
	locations = frame["locations"]
	for player in frame["players"]:
		_adopt(player)
	me = _adopt(frame["you"])
	in_world = true
	entered.emit(frame)


# The server echoes our own row; only other players' rows are passed on.
func _on_moves(frame: Dictionary) -> void:
	var own: int = me.get("id", 0)
	var rows: Array = frame["m"].filter(func(row): return int(row[0]) != own)
	for row in rows:
		_keep_position(row)
	if not rows.is_empty():
		players_moved.emit(rows)


func _keep_position(row: Array) -> void:
	var player: Variant = players.get(int(row[0]))
	if player == null:
		return
	player["p"] = Vector3(row[1], row[2], row[3])
	player["yaw"] = row[4]
	player["s"] = int(row[5])


func _on_join(frame: Dictionary) -> void:
	player_joined.emit(_adopt(frame["player"]))


func _on_leave(frame: Dictionary) -> void:
	var id := int(frame["id"])
	players.erase(id)
	player_left.emit(id)


func _on_looked(frame: Dictionary) -> void:
	var id := int(frame["id"])
	if players.has(id):
		players[id]["look"] = frame["look"]
	look_changed.emit(id, frame["look"])


func _on_notice(frame: Dictionary) -> void:
	if frame["kind"] == "kick":
		_kick_reason = frame["text"]
	notice_received.emit(frame["text"], frame["kind"])


func _on_socket_closed(_code: int, _reason: String) -> void:
	in_world = false
	players.clear()
	ended.emit(_kick_reason)
