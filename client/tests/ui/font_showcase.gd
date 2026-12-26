# A chat history, a chat field and countryballs speaking in many scripts, to look at the fonts.
extends Control

const UiTheme := preload("res://src/ui/ui_theme.gd")
const ChatHistory := preload("res://src/ui/chat_history.gd")
const Toolbar := preload("res://src/ui/toolbar.gd")
const Hud := preload("res://src/ui/hud.gd")
const COUNTRYBALL := "res://src/character/countryball.gd"
const LINES := [
	["Layla", "مرحبا بالعالم! كيف حالك؟"],
	["Noam", "שלום עולם, מה שלומך?"],
	["Ivan", "Привет, мир! Как дела?"],
	["Eleni", "Γειά σου Κόσμε!"],
	["Asha", "नमस्ते दुनिया, क्या हाल है?"],
	["Somchai", "สวัสดีชาวโลก สบายดีไหม"],
	["Minjun", "안녕하세요 세계!"],
	["Haruto", "こんにちは世界、元気ですか？"],
	["Wei", "你好，世界！繁體字也可以。"],
	["Emo", "😀 🇵🇱 👍 ⭐ ❤ → ✓ ∑"],
]
const TYPED := "abc مرحبا بالعالم def שלום"
const HEADING := "مرحبا 你好 Привет नमस्ते"
const HISTORY_SIZE := Vector2(560, 560)
const STAGE_SIZE := Vector2i(560, 640)
const SPACING := Vector2(4.6, 2.7)
const COLUMNS := 2
const CAMERA_DISTANCE := 15.0
const SAY_AGAIN_SECONDS := 4.0

var _balls := []
var _history: Control


func _ready() -> void:
	theme = UiTheme.make()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await Packs.prepare()
	await Packs.need(["countryball"])
	_build_interface()
	_build_stage()
	for line: Array in LINES:
		_history.add_line(Hud.SAID % line)
	speak()
	var again := Timer.new()
	again.wait_time = SAY_AGAIN_SECONDS
	again.timeout.connect(speak)
	add_child(again)
	again.start()


func speak() -> void:
	for i in _balls.size():
		_balls[i].say(LINES[i][1])


func _build_interface() -> void:
	_history = ChatHistory.new()
	add_child(_history)
	_history.position = Vector2(12, 12)
	_history.find_child("Lines", true, false).get_parent().custom_minimum_size.y = 400
	_history.fit(HISTORY_SIZE)
	var heading := UiTheme.heading(HEADING, 24)
	heading.position = Vector2(24, HISTORY_SIZE.y + 4)
	add_child(heading)
	var toolbar := Toolbar.new()
	add_child(toolbar)
	toolbar.chat_field.text = TYPED
	toolbar.chat_field.text_changed.emit(TYPED)


func _build_stage() -> void:
	var holder := SubViewportContainer.new()
	holder.position = Vector2(size.x - STAGE_SIZE.x - 12, 12)
	add_child(holder)
	var stage := SubViewport.new()
	stage.size = STAGE_SIZE
	stage.own_world_3d = true
	holder.add_child(stage)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var rows := ceili(LINES.size() / float(COLUMNS))
	var middle := Vector3(0, rows * SPACING.y * 0.5, 0)
	camera.size = rows * SPACING.y + 0.4
	camera.environment = _sky()
	stage.add_child(camera)
	camera.look_at_from_position(middle + Vector3.FORWARD * CAMERA_DISTANCE, middle)
	stage.add_child(DirectionalLight3D.new())
	for i in LINES.size():
		var ball: Node3D = load(COUNTRYBALL).new()
		stage.add_child(ball)
		var column := (COLUMNS - 1) * 0.5 - i % COLUMNS
		ball.position = Vector3(column * SPACING.x, (rows - 1 - i / COLUMNS) * SPACING.y, 0)
		ball.set_label(LINES[i][0])
		_balls.append(ball)


func _sky() -> Environment:
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color(0.45, 0.66, 0.9)
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color.WHITE
	return sky
