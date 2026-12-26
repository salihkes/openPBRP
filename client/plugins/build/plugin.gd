# Building tools, client half: shows everyone the parts builders made, and gives builders the tools.
extends Node

const Sync := preload("res://plugins/build/sync.gd")
const PartView := preload("res://plugins/build/part_view.gd")
const Lamps := preload("res://plugins/build/lamps.gd")
const Editor := preload("res://plugins/build/editor.gd")
const Cues := preload("res://plugins/build/cues.gd")

var api: RefCounted
var sync := Sync.new()
var view := PartView.new()
var lamps := Lamps.new()
var editor: Editor
var cues: Cues


func start(plugin_api: RefCounted) -> void:
	api = plugin_api
	add_child(sync)
	add_child(view)
	add_child(lamps)
	view.setup(sync.store)
	lamps.setup(sync.store)
	cues = Cues.new(api.get("sounds"), sync.store)
	sync.start(api)
	Game.entered.connect(func(_welcome): _offer_tools())
	_offer_tools()


# The tools need a pointer and keys; touch screens and headsets only show the parts.
func _offer_tools() -> void:
	var may_build := Editor.may_build(api.role()) and not DisplayServer.is_touchscreen_available()
	if may_build and editor == null:
		editor = Editor.new()
		add_child(editor)
		editor.setup(api, sync, cues)
	elif not may_build and editor != null:
		editor.queue_free()
		editor = null
