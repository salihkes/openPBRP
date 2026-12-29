# The chosen server's song, heard from the sign-in screen until its world is ready.
extends CanvasLayer

const UiTheme := preload("res://src/ui/ui_theme.gd")
const SONG := "/assets/loading.mp3?v=%s"
const VERSION_LENGTH := 12
const WANTED := "loading_music"
const ABOVE_SCREENS := 2
const LEVEL_DB := -6.0
const SILENT_DB := -60.0
const FADE_SECONDS := 0.75
const CORNER := Vector2(14, 14)

var _voice := AudioStreamPlayer.new()
var _switch: TextureButton
var _song := ""


func _ready() -> void:
	layer = ABOVE_SCREENS
	_voice.playback_type = _playback()
	add_child(_voice)
	_switch = UiTheme.round_button("music_on", "Music", _turn)
	_switch.name = "Music"
	_switch.position = CORNER
	_switch.hide()
	add_child(_switch)


# Fetches and plays the song with this SHA-256; an empty one means the server has none.
func begin(song: String) -> void:
	stop()
	_song = song
	_switch.visible = song != ""
	_show_state()
	if song != "" and Settings.value(WANTED):
		_play()


func fade_out() -> void:
	_song = ""
	_switch.hide()
	if not _voice.playing:
		return
	var fade := create_tween()
	fade.tween_property(_voice, "volume_db", SILENT_DB, FADE_SECONDS)
	fade.tween_callback(stop)


# Silences the song and lets go of it.
func stop() -> void:
	_song = ""
	_switch.hide()
	_voice.stop()
	_voice.stream = null


func _play() -> void:
	var song := _song
	if _voice.stream == null:
		var bytes := await Packs.verified(SONG % song.left(VERSION_LENGTH), song)
		if bytes.is_empty() or song != _song or not Settings.value(WANTED):
			return
		_voice.stream = AudioStreamMP3.load_from_buffer(bytes)
		_voice.stream.loop = true
	_voice.volume_db = LEVEL_DB
	_voice.play()


func _turn() -> void:
	Settings.put(WANTED, not Settings.value(WANTED))
	_show_state()
	if Settings.value(WANTED):
		_play()
	else:
		_voice.stop()


# A sample plays on while the world is being built, where a stream would halt; but a sample is
# the whole song unpacked, too much for a phone's memory.
func _playback() -> AudioServer.PlaybackType:
	if Settings.is_phone():
		return AudioServer.PLAYBACK_TYPE_STREAM
	return AudioServer.PLAYBACK_TYPE_SAMPLE


func _show_state() -> void:
	_switch.texture_normal = UiTheme.art("music_on" if Settings.value(WANTED) else "music_off")
