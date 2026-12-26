# The audition board: hear every sound event, try its alternatives and keep the ones you like.
extends Control

const Sounds := preload("res://src/sound/sounds.gd")
const SoundPack := preload("res://src/sound/sound_pack.gd")
const Countryball := preload("res://src/character/countryball.gd")
const HOP_SECONDS := TAU / Countryball.BOUNCE_RATE
const WALK_HOPS := 8
const RUN_HOPS := 12
const FALL_SECONDS := 0.6
# The passer-by walks a line this far to each side of the listener, this far in front.
const PASS_REACH := 14.0
const PASS_AHEAD := 3.0
const COLUMNS := ["", "Event", "What it is for", "Set", "Files and where they are from"]
const MARGIN := 12
const ABOUT_WIDTH := 250.0
const FILES_WIDTH := 430.0
const HELP := ("Play hears an event as the game plays it. Where an event has several sets, "
	+ "pick one to hear it at once; Keep these choices writes the picks into sounds.json.")

var _sounds: Node
var _pack: RefCounted
var _status := Label.new()
var _file_labels := {}
var _waiting := []
var _clock := 0.0


func _ready() -> void:
	var listener := Camera3D.new()
	add_child(listener)
	listener.make_current()
	_sounds = Sounds.new()
	add_child(_sounds)
	_sounds.setup(null, null, null)
	_sounds.played.connect(_on_played)
	_pack = SoundPack.new()
	if not _pack.load_table():
		_status.text = "content/sounds/sounds.json could not be read."
	_build()


func _process(delta: float) -> void:
	_clock += delta
	while not _waiting.is_empty() and _waiting[0][0] <= _clock:
		var due: Array = _waiting.pop_front()
		_sounds.play(due[1], due[2])


func _build() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, MARGIN)
	add_child(column)
	column.add_child(_sequences())
	var help := Label.new()
	help.text = HELP
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(help)
	column.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(scroll)
	scroll.add_child(_board())


func _sequences() -> Control:
	var row := HFlowContainer.new()
	_add_button(row, "Walk", _walk.bind(0.0))
	_add_button(row, "Run", _run.bind(0.0))
	_add_button(row, "Walk, then run", _walk_then_run)
	_add_button(row, "Jump and land", _jump_and_land)
	_add_button(row, "Swim", _swim)
	_add_button(row, "Someone walks past (3D)", _walk_past)
	_add_button(row, "Stop", _waiting.clear)
	_add_button(row, "Keep these choices", _keep)
	return row


func _add_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _board() -> Control:
	var grid := GridContainer.new()
	grid.columns = COLUMNS.size()
	grid.add_theme_constant_override("h_separation", MARGIN)
	grid.add_theme_constant_override("v_separation", MARGIN)
	for title: String in COLUMNS:
		grid.add_child(_text(title, 0.0))
	for event: String in _pack.table().get("events", {}):
		_add_row(grid, event)
	return grid


func _add_row(grid: GridContainer, event: String) -> void:
	var raw: Dictionary = _pack.table()["events"][event]
	_add_button(grid, "Play", _sounds.play.bind(event))
	grid.add_child(_text(event, 0.0))
	grid.add_child(_text(str(raw.get("about", "")), ABOUT_WIDTH))
	if raw.has("like"):
		grid.add_child(_text("as %s" % raw["like"], 0.0))
	else:
		grid.add_child(_set_picker(event))
	_file_labels[event] = _text("", FILES_WIDTH)
	grid.add_child(_file_labels[event])
	_describe(event)


func _set_picker(event: String) -> Control:
	var sets: Array = _pack.sets(event)
	if sets.size() < 2:
		return _text(_pack.chosen(event), 0.0)
	var picker := OptionButton.new()
	picker.size_flags_vertical = SIZE_SHRINK_CENTER
	for choice: String in sets:
		picker.add_item(choice)
	picker.select(sets.find(_pack.chosen(event)))
	picker.item_selected.connect(func(index: int): _choose(event, sets[index]))
	return picker


func _text(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	if width > 0.0:
		label.custom_minimum_size.x = width
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _choose(event: String, choice: String) -> void:
	_pack.choose(event, choice)
	_sounds.use(event, choice)
	for shown: String in _file_labels:
		_describe(shown)
	_sounds.play(event)


# The files of the set now in use, then the source and licence of each folder they are in.
func _describe(event: String) -> void:
	var names := []
	var sources := []
	for path: String in _pack.files(event, _pack.chosen(event)):
		var source: Dictionary = _pack.table().get("sources", {}).get(path.get_slice("/", 0), {})
		var credit := "%s (%s)" % [source.get("title", "unknown"), source.get("licence", "?")]
		names.append(path.get_file())
		if not credit in sources:
			sources.append(credit)
	_file_labels[event].text = "%s\n%s" % [", ".join(names), "; ".join(sources)]


func _queue(after: float, event: String, at: Variant = null) -> void:
	_waiting.append([_clock + after, event, at])
	_waiting.sort_custom(func(a: Array, b: Array): return a[0] < b[0])


func _walk(after: float) -> void:
	for i in WALK_HOPS:
		_queue(after + i * HOP_SECONDS, "hop")


func _run(after: float) -> void:
	for i in RUN_HOPS:
		_queue(after + i * HOP_SECONDS / Countryball.RUN_BOUNCE, "hop_run")


func _walk_then_run() -> void:
	_walk(0.0)
	_run(WALK_HOPS * HOP_SECONDS)


func _jump_and_land() -> void:
	_queue(0.0, "jump")
	_queue(FALL_SECONDS, "land")


func _swim() -> void:
	_queue(0.0, "water_enter")
	for i in 4:
		_queue(0.8 + i * 0.75, "swim")
	_queue(3.9, "water_exit")


# Another player walking from far left to far right in front of the listener.
func _walk_past() -> void:
	var stride := Countryball.WALK_SPEED * HOP_SECONDS
	for i in ceili(PASS_REACH * 2.0 / stride) + 1:
		_queue(i * HOP_SECONDS, "hop", Vector3(i * stride - PASS_REACH, 0.0, -PASS_AHEAD))


func _keep() -> void:
	var file := FileAccess.open(SoundPack.TABLE, FileAccess.WRITE)
	if file == null:
		_status.text = "sounds.json could not be written."
		return
	file.store_string(_pack.text())
	_status.text = "The choices are kept in content/sounds/sounds.json."


func _on_played(event: String, file: String) -> void:
	_status.text = "Playing %s: %s" % [event, file]
