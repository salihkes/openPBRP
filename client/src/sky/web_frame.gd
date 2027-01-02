# What the Compatibility renderer's frame does to light, told to the renderers that keep it linear.
extends RefCounted

# What the frame holds. EXPOSED: exposed light, encoded, tone-mapped once the frame is whole, as
# with glow. TONED: light tone-mapped and encoded as each surface is drawn.
enum { UNKNOWN, EXPOSED, TONED }
# The columns of the published row.
enum {
	HEAD, AMBIENT, SUN_WAY, SUN_LIGHT, FOG, MOON_WAY, MOON_LIGHT,
	SKY_UP, ZENITH, HORIZON, GROUND, SUN_GLOW, SUN_FITTED,
}

# The Compatibility renderer draws into a frame of display-encoded colour, and adds a shadowed
# light and blends there. The others match its picture from what is published here.
const COMPATIBILITY := "gl_compatibility"
const PARAMETER := &"web_frame"
const EVERYWHERE := &"web_frame_everywhere"
const TERRAIN := "Terrain"
# The frame has ten bits a channel, and with glow holds a quarter of each value.
const LEVELS := 1023.0
const CORRECTION_SIZE := 4096
# The published texture: the row of values, then the rows web_sky.gd works out.
const COLUMNS := 24
# The first of the columns that hold where shadow-casting lamps stand: see web_lamps.gd.
const LAMPS := 13
const ROWS := 5
# Linear albedo of the level ground a fitted sun is right for.
const FITTED_ALBEDO := 0.3
const FILMIC := {"a": 0.88, "b": 0.6, "c": 0.10, "d": 0.20, "e": 0.01, "f": 0.30}

static var _texture: ImageTexture
static var _is_everywhere := false
static var _image: Image
static var _row := PackedFloat32Array()
static var _corrections := {}
# Instance id of the sky whose environment is the one shown.
static var _publisher := 0


static func is_needed() -> bool:
	return RenderingServer.get_current_rendering_method() != COMPATIBILITY


# The row every shader that includes web_frame.gdshaderinc reads. It is black, which the
# shaders take as nothing known, until a sky publishes.
static func texture() -> ImageTexture:
	if _texture == null:
		_row.resize(COLUMNS * ROWS * 4)
		_image = Image.create_from_data(
			COLUMNS, ROWS, false, Image.FORMAT_RGBAF, _row.to_byte_array())
		_texture = ImageTexture.create_from_image(_image)
	return _texture


# Gives a material whose shader includes web_frame.gdshaderinc the published row.
static func tell(material: ShaderMaterial) -> void:
	if is_needed():
		material.set_shader_parameter(PARAMETER, texture())


# Gives the published row to every shader that asks for it by EVERYWHERE, whoever made its
# materials: another game's shaders, given the frame by web_guest.gd.
static func tell_everywhere() -> void:
	if is_needed() and not _is_everywhere:
		_is_everywhere = true
		RenderingServer.global_shader_parameter_add(EVERYWHERE,
			RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, texture())


# A colour for a shader value that is not marked as a colour where light stays linear: there
# a Color would be decoded on its way, and the shader decodes it as the web's does.
static func plain(color: Color) -> Variant:
	if not is_needed():
		return color
	return Vector4(color.r, color.g, color.b, color.a)


# Gives a planet's ground, which takes its shader's values through its Terrain node, the
# published row. False while the planet has no such node yet.
static func tell_ground(planet: Node) -> bool:
	var terrain := planet.get_node_or_null(TERRAIN) if is_needed() else null
	if terrain == null or not terrain.has_method("set_parameter"):
		return not is_needed()
	terrain.set_parameter(PARAMETER, texture())
	return true


# Publishes a sky's frame: column -> Vector4. Only the sky last seen shown may clear it.
static func publish(sky: Object, values: Dictionary) -> void:
	_publisher = sky.get_instance_id()
	_write(values)


static func withdraw(sky: Object) -> void:
	if _publisher == sky.get_instance_id():
		_publisher = 0
		_write({})


# Keeps the rows below the first: the reflected sky's layers, as web_sky.gd gives them. The
# next publish() sends them.
static func set_sky(rows: PackedFloat32Array) -> void:
	texture()
	for i in rows.size():
		_row[COLUMNS * 4 + i] = rows[i]


# The colours after tone mapping that show a frame holding what the web's holds as the web
# shows it: a row of CORRECTION_SIZE for Environment.adjustment_color_correction.
static func correction(mode: int, white: float) -> ImageTexture:
	var key := Vector2(mode, white)
	if not _corrections.has(key):
		var values := PackedFloat32Array()
		values.resize(CORRECTION_SIZE * 4)
		values.fill(1.0)
		for i in CORRECTION_SIZE:
			var shown := _web_shown(mode, (i + 0.5) / CORRECTION_SIZE, white)
			values[i * 4] = shown
			values[i * 4 + 1] = shown
			values[i * 4 + 2] = shown
		var image := Image.create_from_data(
			CORRECTION_SIZE, 1, false, Image.FORMAT_RGBAF, values.to_byte_array())
		_corrections[key] = ImageTexture.create_from_image(image)
	return _corrections[key]


# The sun a linear sum needs for level ground to land where the web's encoded sum lands it.
# sun and ambient are linear light; facing is the cosine between the sun and straight up.
static func fitted_sun(sun: Vector3, ambient: Vector3, facing: float, exposure: float) -> Vector3:
	var fitted := sun
	for channel in 3:
		var base := FITTED_ALBEDO * ambient[channel] * exposure
		var direct := FITTED_ALBEDO * sun[channel] * facing * exposure
		if direct > 1e-5:
			var landed := decode(encode(base) + encode(direct))
			fitted[channel] = sun[channel] * maxf(landed - base, 0.0) / direct
	return fitted


# Exposed linear light to the frame's encoded value, as the renderer's shader does it.
static func encode(light: float) -> float:
	return maxf(1.055 * pow(maxf(light, 0.0), 0.416666667) - 0.055, 0.0)


static func decode(value: float) -> float:
	return pow((value + 0.055) / 1.055, 2.4) if value > 0.0 else 0.0


# The decoding the renderer's own shaders use: close to decode(), not the same.
static func shader_decode(value: float) -> float:
	return value * (value * (value * 0.305306011 + 0.682171111) + 0.012522878)


static func filmic(light: float, white: float) -> float:
	return _filmic_curve(maxf(light, 0.0)) / _filmic_curve(white)


# The light that filmic() maps to a tone, for tones from 0 to 1.
static func filmic_inverse(tone: float, white: float) -> float:
	var f := FILMIC
	var r: float = tone * _filmic_curve(white) + f.e / f.f
	var a: float = f.a * (r - 1.0)
	var b: float = f.b * (r - f.c)
	var c: float = f.d * (r * f.f - f.e)
	if absf(a) < 1e-9:
		return white
	return (-b - sqrt(maxf(b * b - 4.0 * a * c, 0.0))) / (2.0 * a)


static func _filmic_curve(x: float) -> float:
	var f := FILMIC
	return (x * (f.a * x + f.c * f.b) + f.d * f.e) / (x * (f.a * x + f.b) + f.d * f.f) - f.e / f.f


# What the web shows of a value its frame holds, where a linear renderer that tone-maps and
# encodes that value unexposed shows `shown`.
static func _web_shown(mode: int, shown: float, white: float) -> float:
	var tone := shown / 12.92 if shown < 0.04045 else pow((shown + 0.055) / 1.055, 2.4)
	var value := filmic_inverse(tone, white)
	if mode == TONED:
		return _held(value, 1.0)
	# web_glow.gd has given the value the frame's ten bits by then, and laid the glow over it.
	return clampf(encode(filmic(shader_decode(value), white)), 0.0, 1.0)


# A value as the frame's ten bits hold it.
static func _held(value: float, scale: float) -> float:
	return minf(roundf(value * scale * LEVELS), LEVELS) / (LEVELS * scale)


static func _write(values: Dictionary) -> void:
	texture()
	for i in COLUMNS * 4:
		_row[i] = 0.0
	for column: int in values:
		var value: Vector4 = values[column]
		for i in 4:
			_row[column * 4 + i] = value[i]
	_image.set_data(COLUMNS, ROWS, false, Image.FORMAT_RGBAF, _row.to_byte_array())
	_texture.update(_image)
