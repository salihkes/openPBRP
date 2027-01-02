# A countryball: flag skin, ink outline, eyes, worn items, name tag and speech bubble.
extends Node3D

## A walking hop touched the ground; running says whether it was the quick hop of a run.
signal hopped(running: bool)

const Catalog := preload("res://src/character/catalog.gd")
const Flags := preload("res://src/character/flags.gd")
const Shapes := preload("res://src/character/shapes.gd")
const Tesseract := preload("res://src/character/tesseract.gd")
const InkOutline := preload("res://src/character/ink_outline.gd")
const Fitting := preload("res://src/character/fitting.gd")
const SpeechBubble := preload("res://src/character/speech_bubble.gd")
const Paper := preload("res://src/character/paper.gd")
const FontCoverage := preload("res://src/ui/font_coverage.gd")
const Services := preload("res://src/core/services.gd")
const PlanetSpace := preload("res://src/core/planet_space.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const WebLabel := preload("res://src/sky/web_label.gd")
const Lamps := preload("res://src/planet/lamps.gd")
const SKIN_SHADER := preload("res://src/character/flag_body.gdshader")
const ART := "res://content/countryball/"
const DEFAULT_FLAG := ART + "flag_default.png"
const BLINK_EYES := ART + "eyes_blink.png"
const NEUTRAL_EYES := ART + "eyes_neutral.png"
const WALK_SPEED := 4.0
const RUN_SPEED := 8.0
const MODEL_SCALE := 0.25
const REST_SCALE := Vector3.ONE * MODEL_SCALE
const OLD_UNIT := 0.2
const BALL_REST_HEIGHT := 0.5
const OUTLINE_WIDTH := 0.15
const MOVING_SPEED := 0.1
const BOUNCE_RATE := 8.0
const RUN_BOUNCE := 2.0
# Where in its cycle a hop comes down to the ground.
const HOP_LANDS_AT := PI
const DEFAULT_SQUASH := 0.2
const DEFAULT_BOUNCE := 0.3
const DEFAULT_FACE_OPACITY := 0.5
const SETTLE_RATE := 5.0
const FALL_STRETCH := 0.05
const MOST_FALL_STRETCH := 1.6
const BLINK_SECONDS := 0.15
const FIRST_BLINK := Vector2(2.0, 5.0)
const NEXT_BLINK := Vector2(2.0, 6.0)
const ITEM_RANGE := 70.0
const TAG_RANGE := 90.0
const TAG_FONT_SIZE := 32
const TAG_PIXEL := 0.0034
const TAG_OUTLINE := 10
const TAG_GAP := 0.14
const TAG_HEIGHT := 0.16
const BUBBLE_GAP := 0.1
const MAX_LABEL := 32
const PINNED_SLOT := "decoration"
const OUTERWEAR_SLOT := "outerwear"

static var _meshes := {}
static var _outlines := {}
static var _eye_materials := {}
static var _item_scenes := {}

var first_person := false: set = _set_first_person
## Speed away from the ground, set by whoever moves this ball; it stretches the ball in the air.
var vertical_speed := 0.0

var _model := Node3D.new()
var _body := MeshInstance3D.new()
var _outline := MeshInstance3D.new()
var _eyes := MeshInstance3D.new()
var _paper: Paper
var _items := Node3D.new()
var _tag := Label3D.new()
var _bubble: Node3D = SpeechBubble.new()
var _skin := ShaderMaterial.new()
var _effect: Node3D
var _flag: Texture2D
var _look := {}
var _shape := {}
var _shape_id := ""
var _mood := ""
var _worn := {}
var _tops := {}
var _generation := 0
var _rest_height := BALL_REST_HEIGHT
var _top := 1.0
var _bounce := 0.0
var _can_blink := true
var _blinking := false
var _blink_wait := randf_range(FIRST_BLINK.x, FIRST_BLINK.y)


func _init() -> void:
	_skin.shader = Lamps.lit(SKIN_SHADER)
	WebFrame.tell(_skin)
	Lamps.tell(_skin)
	_body.material_override = _skin
	_outline.material_override = InkOutline.material()
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.scale = REST_SCALE
	for part: Node in [_outline, _body, _eyes, _items]:
		_model.add_child(part)
	add_child(_model)
	_build_tag()
	add_child(_bubble)
	set_flag_texture(null)
	_set_shape(Catalog.PLAIN_LOOK["shape"])
	set_mood(Catalog.PLAIN_LOOK["mood"])


func _enter_tree() -> void:
	var settings := Services.settings()
	if settings != null:
		settings.changed.connect(_on_setting_changed)
	_set_ranges()
	_place_overhead()


func _exit_tree() -> void:
	var settings := Services.settings()
	if settings != null:
		settings.changed.disconnect(_on_setting_changed)


# Flag, shape, mood and items at once. Missing or unknown values fall back to the default look;
# the flag and items appear when they have been fetched.
func apply_look(look: Dictionary) -> void:
	var wanted := Catalog.clean_look(look)
	if wanted == _look:
		return
	var redrawn := Catalog.morph(wanted["flag"]) != Catalog.morph(_look.get("flag", ""))
	_look = wanted
	_generation += 1
	_take_off_all_but(wanted["items"])
	_set_shape(Catalog.resolve_shape(wanted["shape"], wanted["flag"]))
	if redrawn:
		# The flag still worn does not fit a body drawn another way.
		set_flag_texture(null)
	set_mood(wanted["mood"])
	_deliver_flag(_flag_arrived.bind(_generation), wanted["flag"])
	for id: String in wanted["items"]:
		if not _worn.has(id):
			_deliver_item(_put_on.bind(_generation), id)


func set_mood(mood: String) -> void:
	_mood = mood if Catalog.moods().has(mood) else Catalog.PLAIN_LOOK["mood"]
	_can_blink = Catalog.mood(_mood).get("blink", true)
	if not _can_blink:
		_blinking = false
	if not _blinking:
		_show_eyes(_mood_eyes())


# The name shown above the head, as plain text, in whatever script it is written.
func set_label(text: String) -> void:
	_tag.text = SpeechBubble.plain(text).left(MAX_LABEL)
	FontCoverage.cover(_tag.text)
	_place_overhead()


# Shows what the player said, as plain text, in a balloon above the head.
func say(text: String) -> void:
	_place_overhead()
	_bubble.say(text)


# Call once a frame: hops while walking, squashes with speed, stretches in the air and blinks.
func animate(speed: float, on_floor: bool, swimming: bool, delta: float) -> void:
	_blink(delta)
	if speed > MOVING_SPEED and on_floor:
		_hop(speed, delta)
	else:
		_settle(delta)
	if not on_floor and not swimming:
		var stretch := minf(1.0 + absf(vertical_speed) * FALL_STRETCH, MOST_FALL_STRETCH)
		_model.scale = REST_SCALE * Vector3(stretch, 1.0 / stretch, stretch)


# null shows the default flag.
func set_flag_texture(flag: Texture2D) -> void:
	_flag = flag if flag != null else load(DEFAULT_FLAG)
	_write_flag(_skin)
	if _effect != null:
		_effect.set_flag(_flag, _write_flag)
	var morph := Catalog.morph(_look.get("flag", "")) if flag != null else {}
	var is_paper: bool = morph.get("paper", false)
	_eyes.visible = not is_paper and morph.get("eyes", true)
	_body.visible = not is_paper and _effect == null
	_outline.visible = _body.visible
	_show_paper(flag if is_paper else null)


func _show_paper(drawing: Texture2D) -> void:
	if _paper == null:
		if drawing == null:
			return
		_paper = Paper.new(2.0 * BALL_REST_HEIGHT / MODEL_SCALE)
		_model.add_child(_paper)
	_paper.show_drawing(drawing)


func look() -> Dictionary:
	return _look


# Metres from the feet to the top of the ball and whatever it wears.
func height() -> float:
	return _top


# The shape now worn; a look asking for "auto" has been settled into one.
func shape_id() -> String:
	return _shape_id


# The node of an item being worn, or null. It stays hidden until it has been fitted.
func worn(id: String) -> Node3D:
	return _worn.get(id)


# True once every item of the look has arrived and been fitted.
func is_dressed() -> bool:
	return _tops.size() == _look.get("items", []).size()


# Only loaded items can still be fitting. A missing pack must not hold up a portrait.
func is_fitting() -> bool:
	return _tops.size() < _worn.size()


func _set_first_person(hidden: bool) -> void:
	first_person = hidden
	_model.visible = not hidden
	_bubble.muted = hidden
	_place_overhead()


func _build_tag() -> void:
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font = SpeechBubble.text_font()
	_tag.font_size = TAG_FONT_SIZE
	_tag.pixel_size = TAG_PIXEL
	_tag.outline_size = TAG_OUTLINE
	_tag.modulate = Color.WHITE
	_tag.outline_modulate = Color.BLACK
	_tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_tag.visibility_range_end = TAG_RANGE
	add_child(_tag)
	WebLabel.dress(_tag)


# Scene units to a metre where the ball stands.
func _unit() -> float:
	var space := get_parent_node_3d() if is_inside_tree() else null
	return PlanetSpace.unit(space) if space != null else 1.0


# The tag and the items are seen from as many metres wherever the ball stands.
func _set_ranges() -> void:
	var unit := _unit()
	_tag.visibility_range_end = TAG_RANGE * unit
	_bubble.unit = unit
	for id: String in _tops:
		for node: MeshInstance3D in _worn[id].find_children("*", "MeshInstance3D", true, false):
			node.visibility_range_end = ITEM_RANGE * unit


func _on_setting_changed(key: String) -> void:
	if key == "show_name_tags":
		_place_overhead()


func _place_overhead() -> void:
	var tagged: bool = _tag.text != "" and not first_person
	var settings := Services.settings() if is_inside_tree() else null
	if settings != null:
		tagged = tagged and settings.value("show_name_tags")
	_tag.visible = tagged
	_tag.position.y = _top + TAG_GAP
	_bubble.position.y = _top + BUBBLE_GAP + (TAG_GAP + TAG_HEIGHT if tagged else 0.0)


func _set_shape(id: String) -> void:
	if id == _shape_id:
		return
	var wearing := _worn.keys()
	_take_off_all_but([])
	_shape_id = id
	_shape = Catalog.shape(id)
	var ball := _mesh("body")
	var hyper: bool = _shape.get("kind") == Shapes.KIND_HYPERCUBE
	_body.mesh = Shapes.body(ball, id, _shape)
	_body.visible = not hyper
	_outline.mesh = _outline_of(id)
	_outline.visible = not hyper
	_eyes.mesh = Shapes.eyes(_mesh("eyes"), ball.get_aabb(), id, _shape)
	_replace_effect(Tesseract.new() if hyper else null)
	_rest_height = _resting_height()
	_model.position.y = _rest_height
	_show_eyes(_mood_eyes())
	_measure_top()
	for item: String in wearing:
		_put_on(_item_scenes.get(item), item, _generation)


func _replace_effect(effect: Node3D) -> void:
	if _effect != null:
		_effect.queue_free()
	_effect = effect
	var rig := Transform3D.IDENTITY
	if effect != null:
		effect.build_cells(_mesh("body"), _shape.get("face_opacity", DEFAULT_FACE_OPACITY))
		effect.set_flag(_flag, _write_flag)
		_model.add_child(effect)
		rig = effect.rig_transform()
	_eyes.transform = rig
	_items.transform = rig


# Half the body's height, so it rests on the ground; the ball keeps the clearance it always had.
func _resting_height() -> float:
	var kind: Variant = _shape.get("kind")
	if kind == Shapes.KIND_ROUND:
		return BALL_REST_HEIGHT
	if kind == Shapes.KIND_HYPERCUBE:
		return _shape.get("frame_extent", Tesseract.REACH) * MODEL_SCALE
	return _body.mesh.get_aabb().size.y * 0.5 * MODEL_SCALE


func _measure_top() -> void:
	_top = _rest_height * 2.0
	for id: String in _tops:
		_top = maxf(_top, _rest_height + _tops[id] * MODEL_SCALE)
	_place_overhead()


func _hop(speed: float, delta: float) -> void:
	var running := speed > (WALK_SPEED + RUN_SPEED) * 0.5
	var squash: float = _shape.get("squash", DEFAULT_SQUASH)
	var landings := floorf((_bounce - HOP_LANDS_AT) / TAU)
	_bounce += delta * BOUNCE_RATE * (RUN_BOUNCE if running else 1.0)
	if floorf((_bounce - HOP_LANDS_AT) / TAU) > landings:
		hopped.emit(running)
	var flat := 1.0 - minf(speed / RUN_SPEED, 1.0) * squash
	var wide := 1.0 + squash * 0.5
	_model.scale = REST_SCALE * Vector3(wide, flat, wide)
	var reach: float = _shape.get("bounce", DEFAULT_BOUNCE) * OLD_UNIT
	_model.position.y = _rest_height + sin(_bounce) * reach


func _settle(delta: float) -> void:
	var weight := minf(delta * SETTLE_RATE, 1.0)
	_model.scale = _model.scale.lerp(REST_SCALE, weight)
	_model.position.y = lerpf(_model.position.y, _rest_height, weight)
	_bounce = 0.0


func _blink(delta: float) -> void:
	if not _can_blink:
		return
	_blink_wait -= delta
	if _blink_wait > 0.0:
		return
	_blinking = not _blinking
	_blink_wait = BLINK_SECONDS if _blinking else randf_range(NEXT_BLINK.x, NEXT_BLINK.y)
	_show_eyes(load(BLINK_EYES) if _blinking else _mood_eyes())


func _mood_eyes() -> Texture2D:
	var path: Variant = Catalog.mood(_mood).get("eyes")
	if path is String and path.begins_with(ART) and ResourceLoader.exists(path):
		return load(path)
	return load(NEUTRAL_EYES)


func _show_eyes(art: Texture2D) -> void:
	if _effect != null:
		_effect.set_eye_texture(art)
		_eyes.material_override = _effect.eye_material
		return
	if not _eye_materials.has(art):
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = art
		_eye_materials[art] = WebSurface.of(material)
	_eyes.material_override = _eye_materials[art]


func _write_flag(material: ShaderMaterial) -> void:
	var panels: Array = Shapes.panels(_mesh("body"))["panels"]
	material.set_shader_parameter("flag", _flag)
	material.set_shader_parameter("plain", Flags.layout_of(_flag) == Flags.LAYOUT_PLAIN)
	material.set_shader_parameter("back_panel", _corners(panels[0]))
	material.set_shader_parameter("front_panel", _corners(panels[1]))


static func _corners(panel: Dictionary) -> Vector4:
	return Vector4(panel["min"].x, panel["min"].y, panel["max"].x, panel["max"].y)


func _take_off_all_but(kept: Array) -> void:
	for id: String in _worn.keys():
		if not kept.has(id):
			_worn[id].get_parent().remove_child(_worn[id])
			_worn[id].queue_free()
			_worn.erase(id)
			_tops.erase(id)
	_pin_decoration()
	_measure_top()


# The item stays hidden until it has been fitted to the shape being worn.
func _put_on(scene: PackedScene, id: String, generation: int) -> void:
	if generation != _generation or scene == null or _worn.has(id):
		return
	var item := scene.instantiate() as Node3D
	if item == null:
		return
	item.name = id
	item.visible = false
	_items.add_child(item)
	_worn[id] = item
	_deliver_fit(_wear_fitted.bind(id, item), id, item, _shape_id, _shape)


func _wear_fitted(fit: Dictionary, id: String, item: Node3D) -> void:
	if _worn.get(id) != item:
		return
	Fitting.dress(item, fit)
	WebSurface.dress(item)
	var mount: Node3D = _effect.mount(fit["rides"]) if _effect != null else null
	if mount != null:
		item.reparent(mount, false)
	for node: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		node.visibility_range_end = ITEM_RANGE * _unit()
	InkOutline.apply(item, OUTLINE_WIDTH)
	item.visible = true
	_tops[id] = fit["top"]
	_pin_decoration()
	_measure_top()


# Lifts the decoration clear of the outerwear worn; either of the two may finish fitting first.
func _pin_decoration() -> void:
	var pin: Node3D
	var lift := 0.0
	for id: String in _tops:
		var entry := Catalog.item(id)
		if entry.get("slot") == PINNED_SLOT:
			pin = _worn[id]
		elif entry.get("slot") == OUTERWEAR_SLOT:
			lift = entry.get("pin_lift", 0.0)
	if pin != null:
		pin.position = Fitting.pin_offset(pin, _mesh("body"), lift)


func _flag_arrived(flag: Texture2D, generation: int) -> void:
	if generation == _generation:
		set_flag_texture(flag)


# These wait without holding the ball, which may be gone when the answer comes: a callback
# on a freed ball is not valid and is dropped.
static func _deliver_flag(arrived: Callable, id: String) -> void:
	var flag: Texture2D = null
	if id != "":
		flag = await Flags.texture(id)
	if arrived.is_valid():
		arrived.call(flag)


static func _deliver_item(put_on: Callable, id: String) -> void:
	var scene := await _item_scene(id)
	if put_on.is_valid():
		put_on.call(scene, id)


static func _deliver_fit(
	wear: Callable, id: String, item: Node3D, shape_id: String, shape: Dictionary
) -> void:
	var fit := await Fitting.result(id, item, _mesh("body"), shape_id, shape)
	if wear.is_valid() and is_instance_valid(item):
		wear.call(fit)


static func _item_scene(id: String) -> PackedScene:
	if _item_scenes.has(id):
		return _item_scenes[id]
	var path := Catalog.item_scene(id)
	if path == "" or not await Services.packs().need([Catalog.item(id)["pack"]]):
		return null
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	_item_scenes[id] = load(path)
	return _item_scenes[id]


static func _mesh(part: String) -> Mesh:
	if not _meshes.has(part):
		_meshes[part] = load("%s%s.res" % [ART, part])
	return _meshes[part]


func _outline_of(id: String) -> Mesh:
	if _shape.get("kind") == Shapes.KIND_ROUND:
		return _mesh("outline")
	if not _outlines.has(id):
		_outlines[id] = _body.mesh.create_outline(OUTLINE_WIDTH)
	return _outlines[id]
