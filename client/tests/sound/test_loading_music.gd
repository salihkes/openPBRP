# The song of the wait: played only where a server has one, quieted by its button, gone at the end.
extends "res://tests/ui/ui_test.gd"

const LOADING_MUSIC := "res://src/sound/loading_music.gd"
const WANTED := "loading_music"
const SONG := "0123456789abcdef"

var _music: CanvasLayer
var _settings: Node


func run() -> void:
	fewest_checks = 9
	_settings = root.get_node("Settings")
	var before: bool = _settings.value(WANTED)
	_settings.put(WANTED, true)
	_music = load(LOADING_MUSIC).new()
	root.add_child(_music)
	await settle()
	_keeps_quiet_without_a_song()
	await _asks_for_the_song()
	await _is_quieted()
	_settings.put(WANTED, before)
	_music.queue_free()


func _button() -> TextureButton:
	return _music.get_node("Music")


func _keeps_quiet_without_a_song() -> void:
	_music.begin("")
	checks.ok(not _button().visible, "a server without a song shows no button")
	checks.same(packs.files, [], "and nothing is fetched")


func _asks_for_the_song() -> void:
	_music.begin(SONG)
	await settle()
	checks.ok(_button().visible, "a song brings its button")
	checks.same(packs.files, [["/assets/loading.mp3?v=0123456789ab", SONG]],
			"the song is asked for by its version and checked against its hash")
	_music.fade_out()
	checks.ok(not _button().visible, "the button goes when the world is ready")


func _is_quieted() -> void:
	_music.begin(SONG)
	await settle()
	_button().pressed.emit()
	checks.same(_settings.value(WANTED), false, "the button turns the music off")
	packs.files.clear()
	_music.begin(SONG)
	await settle()
	checks.same(packs.files, [], "music that is off is not even fetched")
	checks.ok(_button().visible, "its button stays, to turn it on again")
	_button().pressed.emit()
	await settle()
	checks.same(packs.files.size(), 1, "turning it on fetches the song")
