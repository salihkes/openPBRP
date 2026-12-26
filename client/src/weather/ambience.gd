# The sound of the weather as six loops, from wind to rain on the roof.
extends Node

const WorldBus := preload("res://src/sound/world_bus.gd")
const STEMS := {
	"wind": "res://content/sky/wind.wav",
	"gust": "res://content/sky/gust.wav",
	"grains": "res://content/sky/grains.wav",
	"rain": "res://content/sky/rain.wav",
	"drops": "res://content/sky/drops.wav",
	"roof": "res://content/sky/roof.wav",
}
# How much of the open-air sound is lost under full cover.
const COVER_MUFFLING := 0.84
const SILENT := 0.00035
const FADE_RATE := 2.4

var _voices := {}
var _gains := {}


func setup() -> void:
	var bus := WorldBus.ensure()
	for key: String in STEMS:
		var voice := AudioStreamPlayer.new()
		voice.name = key.capitalize()
		voice.bus = bus
		voice.stream = load(STEMS[key])
		voice.volume_db = linear_to_db(SILENT)
		add_child(voice)
		_voices[key] = voice
		_gains[key] = 0.0


# wx is the weather where the listener stands; cover is 0 under open sky and 1 under a roof.
func update(delta: float, wx: Dictionary, cover: float) -> void:
	var speed: float = wx.wind.length()
	var breeze := smoothstep(0.6, 12.0, speed)
	var squall := smoothstep(5.0, 23.0, speed)
	var rain := sqrt(wx.rain)
	var pitch := 0.83 + 0.34 * squall
	var open := 1.0 - COVER_MUFFLING * cover
	_layer("wind", 0.236 * breeze * open * (1.0 - 0.4 * wx.fog * (1.0 - breeze)), pitch, delta)
	_layer("gust", 0.31 * squall * open, pitch, delta)
	_layer("grains", 0.135 * sqrt(wx.blizzard) * open, 0.9 + speed * 0.009, delta)
	_layer("rain", 0.23 * rain * open, 0.96 + 0.08 * rain, delta)
	_layer("drops", 0.155 * pow(wx.rain, 0.41) * open, 0.97 + 0.04 * breeze, delta)
	_layer("roof", 0.189 * rain * cover, 0.96, delta)


func _layer(key: String, target: float, pitch: float, delta: float) -> void:
	var voice: AudioStreamPlayer = _voices[key]
	var rate := 1.0 - exp(-delta * FADE_RATE)
	var gain := lerpf(_gains[key], target, rate)
	_gains[key] = gain
	if gain < SILENT:
		voice.stop()
		return
	voice.volume_db = linear_to_db(gain)
	voice.pitch_scale = lerpf(voice.pitch_scale, pitch, rate)
	if not voice.playing:
		voice.play()
