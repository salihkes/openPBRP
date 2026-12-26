# Editor tool: bakes the cloud noise volumes and the thunder recordings into the sky pack.
extends SceneTree

const FOLDER := "res://content/sky"
const SHAPE := {"file": "cloud_shape.res", "size": 96, "seed": 8128, "frequency": 0.043,
	"octaves": 4, "gain": 0.52, "cellular": false}
const EROSION := {"file": "cloud_erosion.res", "size": 64, "seed": 2197, "frequency": 0.084,
	"octaves": 3, "gain": 0.48, "cellular": true}
const SEAM_BLEND := 0.1
const THUNDER_RATE := 12000
const THUNDER_FILES := ["thunder_near_a.res", "thunder_near_b.res", "thunder_far.res"]
const THUNDER_SEED := 10294
const THUNDER_SEED_STEP := 1291
const THUNDER_PEAK := 27900.0
const FADE_OUT_FRAMES := 1820.0


func _init() -> void:
	# A headless renderer keeps no texture data to save.
	if DisplayServer.get_name() == "headless":
		push_error("run the sky bake with a window, not --headless")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(FOLDER)
	for recipe: Dictionary in [SHAPE, EROSION]:
		_save(_volume(recipe), recipe["file"])
	for variant in THUNDER_FILES.size():
		_save(_rumble(variant), THUNDER_FILES[variant])
	quit(0)


func _save(resource: Resource, file: String) -> void:
	var path := "%s/%s" % [FOLDER, file]
	var error := ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
	assert(error == OK, "cannot save %s" % path)
	print("%s  %d bytes" % [path, FileAccess.get_file_as_bytes(path).size()])


func _volume(recipe: Dictionary) -> ImageTexture3D:
	var noise := FastNoiseLite.new()
	noise.seed = recipe["seed"]
	noise.frequency = recipe["frequency"]
	noise.fractal_octaves = recipe["octaves"]
	noise.fractal_gain = recipe["gain"]
	if recipe["cellular"]:
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var size: int = recipe["size"]
	var slices := noise.get_seamless_image_3d(size, size, size, recipe["cellular"], SEAM_BLEND)
	for slice: Image in slices:
		slice.convert(Image.FORMAT_R8)
	var texture := ImageTexture3D.new()
	texture.create(Image.FORMAT_R8, size, size, size, false, slices)
	return texture


# Thunder as filtered pressure impulses: a sharp onset nearby, a long roll far away.
func _rumble(variant: int) -> AudioStreamWAV:
	var distant := variant == 2
	var frames := int((4.9 if distant else 3.5 + variant * 0.41) * THUNDER_RATE)
	var state := {"bass": 0.0, "mid": 0.0, "dc": 0.0, "swell": 0.0, "impulse": 0.0,
		"crack": 0.13 if distant else 1.0, "next": 0, "snare": 0.29 if distant else 0.61}
	var rng := RandomNumberGenerator.new()
	rng.seed = THUNDER_SEED + variant * THUNDER_SEED_STEP
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var level := _rumble_sample(state, rng, i, distant)
		var attack_slope := 16.0 if distant else 270.0
		var t := float(i) / THUNDER_RATE
		var envelope := minf(1.0, t * attack_slope) * minf(1.0, (frames - i) / FADE_OUT_FRAMES)
		data.encode_s16(2 * i, int(tanh(level) * envelope * THUNDER_PEAK))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = THUNDER_RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = data
	return wav


func _rumble_sample(s: Dictionary, rng: RandomNumberGenerator, i: int, distant: bool) -> float:
	var t := float(i) / THUNDER_RATE
	var noise := rng.randf_range(-1.0, 1.0)
	s.bass += (noise - s.bass) * 0.049
	s.mid += (noise - s.mid) * 0.22
	s.dc += (s.bass - s.dc) * 0.013
	if i == s.next:
		s.impulse = rng.randf_range(0.32, 0.87) * exp(-t * 0.79)
		s.next += int(THUNDER_RATE * rng.randf_range(0.045, 0.18) * (1.0 + t * 2.0))
		if t < 0.37:
			s.crack += s.snare * rng.randf()
	s.impulse *= 0.987
	s.swell = minf(1.55, s.swell * 0.99946 + s.impulse * 0.014)
	s.crack *= 0.9976
	var attack: float = (noise * 0.31 + s.mid * 0.90) * s.crack
	var body: float = (s.bass - s.dc) * (1.27 * exp(-t * 1.65) + 1.35 * s.swell)
	var tail: float = (s.bass - s.dc) * exp(-t * (0.53 if distant else 0.77))
	return attack + body + tail + s.mid * 0.26 * exp(-t * 3.6)
