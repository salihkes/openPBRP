# The blurred layers of the sky the Compatibility renderer reflects, as its own filter makes them.
extends RefCounted

const WebFrame := preload("res://src/sky/web_frame.gd")
# The renderer keeps the reflected sky in six layers, blurred more from one to the next. The
# first two are as good as sharp; these are the rest, with the samples its filter takes.
const LAYERS := [2, 3, 4, 5]
const LAYER_STEPS := 4.0
const LAYER_SAMPLES := {2: 16, 3: 32, 4: 128, 5: 128}
const GLOW_POWER := 48.0
# The reflected sky has faces of 64 texels: one texel's angle and share of the sphere.
const TEXEL_ANGLE := PI / 128.0
const TEXEL_SOLID_ANGLE := 4.0 * PI / (6.0 * 64.0 * 64.0)
# Each sample is spread over its coarser texel, and turned to lie every way around.
const SPREADS := [Vector2.ZERO, Vector2(0.61, 0.0), Vector2(-0.61, 0.0), Vector2(0.0, 0.61),
	Vector2(0.0, -0.61)]
const TURNS := 4
# The sky's colour is worked out at this many heights, from straight down to straight up.
const HEIGHTS := 65
const COLUMNS := WebFrame.COLUMNS

# Layer -> [for each column, the share of its samples at each height; the sun's glow there].
static var _layers := {}
static var _key := []
static var _rows := PackedFloat32Array()


# One row a layer for WebFrame.set_sky(). By height: the colour a sharp sky would be drawn with
# to be kept as the layer keeps it; in a, the sun's glow it gathers that far from the sun.
static func rows(zenith: Vector3, horizon: Vector3, ground: Vector3, exposure: float,
		white: float) -> PackedFloat32Array:
	var key := [zenith, horizon, ground, exposure, white]
	if key == _key:
		return _rows
	_key = key
	_rows.resize(LAYERS.size() * COLUMNS * 4)
	var kept := PackedVector3Array()
	for i in HEIGHTS:
		var height := i * 2.0 / (HEIGHTS - 1) - 1.0
		var color := horizon.lerp(zenith, sqrt(height)) if height > 0.0 \
			else horizon.lerp(ground, smoothstep(0.0, 0.18, -height))
		kept.append(_kept(color, exposure, white))
	for i in LAYERS.size() * COLUMNS:
		var layer: Array = _layer(LAYERS[i / COLUMNS])
		var light := _gathered(layer[0], i % COLUMNS, kept)
		_rows[i * 4] = _as_drawn(light.x, exposure, white)
		_rows[i * 4 + 1] = _as_drawn(light.y, exposure, white)
		_rows[i * 4 + 2] = _as_drawn(light.z, exposure, white)
		_rows[i * 4 + 3] = layer[1][i % COLUMNS]
	return _rows


# The renderer keeps its reflected sky exposed and tone-mapped: the light kept for a colour.
static func _kept(color: Vector3, exposure: float, white: float) -> Vector3:
	return Vector3(WebFrame.filmic(WebFrame.shader_decode(color.x) * exposure, white),
		WebFrame.filmic(WebFrame.shader_decode(color.y) * exposure, white),
		WebFrame.filmic(WebFrame.shader_decode(color.z) * exposure, white))


# The light a layer keeps toward a column's direction, from the light kept at each height.
static func _gathered(shares: PackedFloat32Array, column: int, kept: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for i in HEIGHTS:
		sum += kept[i] * shares[column * HEIGHTS + i]
	return sum


# The display-encoded colour a sky would be drawn with for the renderer to keep this light.
static func _as_drawn(kept: float, exposure: float, white: float) -> float:
	var light := WebFrame.filmic_inverse(minf(kept, 1.0), white) / exposure
	var c := (sqrt(0.000156822 + 2.728684444 * light) - 0.012522878) / 1.364342222
	for i in 2:
		var slope := c * (c * 0.915918033 + 1.364342222) + 0.012522878
		c -= (WebFrame.shader_decode(c) - light) / slope
	return c


# Where a layer's samples fall around each column's direction: the share at each height, and
# how much of the sun's glow they gather.
static func _layer(layer: int) -> Array:
	if _layers.has(layer):
		return _layers[layer]
	var samples := PackedVector4Array()
	for sample in _filter_samples(layer):
		samples.append_array(_spread(sample))
	var shares := PackedFloat32Array()
	shares.resize(COLUMNS * HEIGHTS)
	var glow := PackedFloat32Array()
	glow.resize(COLUMNS)
	for column in COLUMNS:
		var height := (column + 0.5) / COLUMNS * 2.0 - 1.0
		var facing := Vector3(sqrt(1.0 - height * height), height, 0.0)
		var around := Basis(Vector3.BACK, facing.cross(Vector3.BACK), facing)
		for sample in samples:
			var toward := around * Vector3(sample.x, sample.y, sample.z)
			var at := (clampf(toward.y, -1.0, 1.0) + 1.0) * 0.5 * (HEIGHTS - 1)
			var above := column * HEIGHTS + mini(int(at) + 1, HEIGHTS - 1)
			shares[column * HEIGHTS + int(at)] += sample.w * (1.0 - fposmod(at, 1.0))
			shares[above] += sample.w * fposmod(at, 1.0)
			glow[column] += pow(maxf(toward.y, 0.0), GLOW_POWER) * sample.w
	_layers[layer] = [shares, glow]
	return _layers[layer]


# The filter's samples for a layer, around +Z: x and y of each direction, the angle of the
# texel it is read from, and its weight.
static func _filter_samples(layer: int) -> Array[Vector4]:
	var count: int = LAYER_SAMPLES[layer]
	var spread := pow(layer / LAYER_STEPS, 8.0)
	var drawn: Array[Vector4] = []
	var total := 0.0
	for i in count:
		var cos_theta := sqrt((1.0 - _radical_inverse(i))
			/ (1.0 + (spread - 1.0) * _radical_inverse(i)))
		var turn := TAU * i / count
		var half := Vector3(cos(turn), sin(turn), 0.0) * sqrt(1.0 - cos_theta * cos_theta) \
			+ Vector3.BACK * cos_theta
		var toward := 2.0 * half.z * half - Vector3.BACK
		if toward.z > 0.0:
			drawn.append(Vector4(toward.x, toward.y, toward.z, _texel(layer, cos_theta, count)))
			total += toward.z
	for i in drawn.size():
		drawn[i] = Vector4(drawn[i].x, drawn[i].y, drawn[i].w, drawn[i].z / total)
	return drawn


# The angle of the texel the filter reads a sample from: it reads a coarser copy of the sky the
# wider the sample's share of the sphere.
static func _texel(layer: int, cos_theta: float, count: int) -> float:
	var spread := pow(layer / LAYER_STEPS, 8.0)
	var density := spread / (PI * pow(cos_theta * cos_theta * (spread - 1.0) + 1.0, 2.0))
	var solid_angle := 1.0 / (count * (density / 4.0 + 0.0001) + 0.0001)
	var coarseness := maxf(1.0, 0.5 * log(solid_angle / TEXEL_SOLID_ANGLE) / log(2.0)
		+ maxf(1.0, layer - 3.0))
	return TEXEL_ANGLE * pow(2.0, coarseness)


# A sample spread over its texel and turned every way around +Z, as the filter's few samples
# lie differently around every direction: directions, each with its share of the layer in w.
static func _spread(sample: Vector4) -> PackedVector4Array:
	var toward := Vector3(sample.x, sample.y, sqrt(maxf(0.0, 1.0 - sample.x * sample.x
		- sample.y * sample.y)))
	var aside := toward.cross(Vector3.RIGHT).normalized()
	var share := sample.w / (TURNS * SPREADS.size())
	var spread := PackedVector4Array()
	for i in TURNS * SPREADS.size():
		var offset: Vector2 = SPREADS[i % SPREADS.size()]
		var blurred := (toward + (aside * offset.x + toward.cross(aside) * offset.y)
			* sample.z).normalized().rotated(Vector3.BACK, TAU * (i / SPREADS.size()) / TURNS)
		spread.append(Vector4(blurred.x, blurred.y, blurred.z, share))
	return spread


static func _radical_inverse(index: int) -> float:
	var bits := index
	var reversed := 0
	for i in 32:
		reversed = (reversed << 1) | (bits & 1)
		bits >>= 1
	return reversed * 2.3283064365386963e-10
