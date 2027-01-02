# What a player just said, in a balloon over their head that faces the viewer and fades away.
extends Node3D

const SHADER := preload("res://src/character/speech_bubble.gdshader")
const FontCoverage := preload("res://src/ui/font_coverage.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const WebLabel := preload("res://src/sky/web_label.gd")
const FONT_SIZE := 32
const PIXEL := 0.0034
const MAX_TEXT_WIDTH := 400.0
const MAX_LINES := 4
const MAX_CHARACTERS := 220
const LINE_SPACING := 2.0
const PADDING := Vector2(22.0, 14.0)
const TAIL := 18.0
const CORNER := 16.0
const RIM := 2.0
const FILL := Color.WHITE
const INK := Color("243747")
const TEXT_COLOUR := Color("14212b")
const SHORTEST := 5.0
const LONGEST := 12.0
const BASE_SECONDS := 4.0
const SECONDS_PER_CHARACTER := 0.055
const FADE_SECONDS := 0.35
const NEAR := 5.0
const LARGEST_SCALE := 3.0
const ELLIPSIS := "…"
const FIRST_PRINTABLE := 32

## While set the balloon keeps its time but is not drawn.
var muted := false
## Scene units to a metre where the speaker stands.
var unit := 1.0

var _panel := MeshInstance3D.new()
var _text := Label3D.new()
var _material := ShaderMaterial.new()
var _remaining := 0.0
var _said := ""


func _init() -> void:
	_material.shader = SHADER
	WebFrame.tell(_material)
	_material.set_shader_parameter("corner", CORNER * PIXEL)
	_material.set_shader_parameter("rim", RIM * PIXEL)
	_material.set_shader_parameter("tail", TAIL * PIXEL)
	_material.set_shader_parameter("fill", WebFrame.plain(FILL))
	_material.set_shader_parameter("ink", WebFrame.plain(INK))
	_panel.mesh = QuadMesh.new()
	_panel.material_override = _material
	_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_panel)
	_text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_text.font = text_font()
	_text.font_size = FONT_SIZE
	_text.pixel_size = PIXEL
	_text.outline_size = 0
	_text.modulate = TEXT_COLOUR
	_text.line_spacing = LINE_SPACING
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.render_priority = 1
	_text.font.changed.connect(_on_font_changed)
	add_child(_text)
	WebLabel.dress(_text)
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0.0:
		clear()
		return
	visible = not muted
	var fade := minf(1.0, _remaining / FADE_SECONDS)
	_material.set_shader_parameter("fade", fade)
	_text.modulate.a = fade
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var far := global_position.distance_to(camera.global_position) / unit
		scale = Vector3.ONE * clampf(far / NEAR, 1.0, LARGEST_SCALE)


# Shows text as written, in whatever script: it is never read as markup. An empty text clears
# the balloon.
func say(text: String) -> void:
	if not _lay_out(text):
		clear()
		return
	FontCoverage.cover(_text.text)
	_said = text
	_remaining = clampf(BASE_SECONDS + text.length() * SECONDS_PER_CHARACTER, SHORTEST, LONGEST)
	set_process(true)
	_process(0.0)


func clear() -> void:
	_remaining = 0.0
	visible = false
	set_process(false)


func seconds_left() -> float:
	return _remaining


# A font for another script can arrive while the balloon is up: its words are laid out again.
func _on_font_changed() -> void:
	if _remaining > 0.0:
		_lay_out(_said)


# False when there is nothing to show.
func _lay_out(text: String) -> bool:
	var lines := wrapped(plain(text), _text.font)
	if lines.is_empty():
		return false
	_text.text = "\n".join(lines)
	_fit(lines)
	return true


# The project's own font when it has one, so speech can show every script that font covers.
# In another game's scene that font is the other game's, and ours comes with this code.
static func text_font() -> Font:
	var brought := FontCoverage.brought_font()
	if brought != null:
		return brought
	var theme := ThemeDB.get_project_theme()
	if theme != null and theme.default_font != null:
		return theme.default_font
	return ThemeDB.fallback_font


# One line of printable text: line breaks and control characters become spaces.
static func plain(text: String) -> String:
	var kept := ""
	for character in text.left(MAX_CHARACTERS * 2):
		kept += character if character.unicode_at(0) >= FIRST_PRINTABLE else " "
	kept = kept.strip_edges()
	if kept.length() > MAX_CHARACTERS:
		kept = kept.left(MAX_CHARACTERS - 1) + ELLIPSIS
	return kept


# The text broken into at most MAX_LINES lines that fit the balloon, the last cut short if needed.
static func wrapped(text: String, font: Font) -> PackedStringArray:
	var lines := PackedStringArray()
	if text.is_empty():
		return lines
	var paragraph := TextParagraph.new()
	paragraph.width = MAX_TEXT_WIDTH
	paragraph.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(text, font, FONT_SIZE)
	for i in mini(paragraph.get_line_count(), MAX_LINES):
		var span := paragraph.get_line_range(i)
		lines.append(text.substr(span.x, span.y - span.x).strip_edges())
	if paragraph.get_line_count() > MAX_LINES:
		var last := lines[MAX_LINES - 1]
		lines[MAX_LINES - 1] = last.left(maxi(last.length() - 2, 0)).strip_edges() + ELLIPSIS
	return lines


func _fit(lines: PackedStringArray) -> void:
	var widest := 0.0
	for line in lines:
		widest = maxf(widest, _text.font.get_string_size(line, 0, -1, FONT_SIZE).x)
	var line_height := _text.font.get_height(FONT_SIZE) + LINE_SPACING
	var content := Vector2(widest, lines.size() * line_height) + PADDING * 2.0
	var size := (content + Vector2(0.0, TAIL)) * PIXEL
	(_panel.mesh as QuadMesh).size = size
	(_panel.mesh as QuadMesh).center_offset = Vector3(0.0, size.y * 0.5, 0.0)
	_material.set_shader_parameter("panel_size", size)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.offset = Vector2(0.0, TAIL + content.y * 0.5)
