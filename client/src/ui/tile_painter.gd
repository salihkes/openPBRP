# Paints still pictures of looks, one at a time, and keeps them for reuse.
extends Node

signal painted(key: String, picture: Texture2D)

const AvatarStage := preload("res://src/ui/avatar_stage.gd")
const SIDE := 192
const KEPT := 96

var _stage: SubViewport
var _pictures := {}
var _waiting := []
var _painting := false


func _ready() -> void:
	_stage = AvatarStage.new(SIDE)
	add_child(_stage)


func key_of(look: Dictionary) -> String:
	return JSON.stringify(look)


# The picture of this look, or null while it is still being painted; painted says when.
func picture(look: Dictionary) -> Texture2D:
	var key := key_of(look)
	if _pictures.has(key):
		return _pictures[key]
	if not _waiting.has(look):
		_waiting.append(look)
	if not _painting:
		_paint_waiting()
	return null


func _paint_waiting() -> void:
	_painting = true
	while not _waiting.is_empty():
		var look: Dictionary = _waiting.pop_front()
		await _stage.show_look(look)
		_stage.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		_keep(key_of(look), _stage.get_texture().get_image())
	_painting = false


# A headless run draws nothing, so there is no image to keep.
func _keep(key: String, image: Image) -> void:
	if image == null or image.is_empty():
		return
	if _pictures.size() >= KEPT:
		_pictures.erase(_pictures.keys()[0])
	_pictures[key] = ImageTexture.create_from_image(image)
	painted.emit(key, _pictures[key])
