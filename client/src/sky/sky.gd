# The sky, sun, clouds and air around the planet. Day and night come from the sun vector alone.
extends Node3D

const Quality := preload("res://src/sky/quality.gd")
const DOME := preload("res://src/sky/sky_dome.gdshader")
const DOME_LITE := preload("res://src/sky/sky_dome_lite.gdshader")
const AERIAL := preload("res://src/sky/aerial.gdshader")
const AERIAL_LITE := preload("res://src/sky/aerial_lite.gdshader")
const AERIAL_PEAKS := preload("res://src/sky/aerial_peaks.gdshader")
const AERIAL_LITE_PEAKS := preload("res://src/sky/aerial_lite_peaks.gdshader")
const RADIANCE := preload("res://src/sky/sky_radiance.gdshader")
const CLOUD_SHAPE := "res://content/sky/cloud_shape.res"
const CLOUD_EROSION := "res://content/sky/cloud_erosion.res"

# What each quality tier draws. Steps are samples along one view ray. A shadowed light is only
# summed correctly with the rest when glow is on, so the two always go together.
const TIERS := {
	Quality.LOW: {"lite": true, "cloud_steps": 1, "air_steps": 3, "fine_light": false,
		"shadows": false, "shadow_mode": DirectionalLight3D.SHADOW_ORTHOGONAL, "glow": false},
	Quality.MEDIUM: {"lite": false, "cloud_steps": 12, "air_steps": 5, "fine_light": false,
		"shadows": true, "shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "glow": true},
	Quality.HIGH: {"lite": false, "cloud_steps": 28, "air_steps": 9, "fine_light": true,
		"shadows": true, "shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "glow": true},
}

# Heights above the surface as fractions of the planet's radius.
const AIR_HEIGHT := 0.56
const CLOUD_FLOOR := 0.285
const CLOUD_THICKNESS := 0.095
const AERIAL_FADE := Vector2(0.06, 0.22)
const AERIAL_FADE_PEAKS := Vector2(0.12, 0.31)
# Over mountains the sky is tall near the ground and thins to these heights seen from space.
const ORBIT_FADE := Vector2(0.41, 0.92)
const ORBIT_AIR_HEIGHT := 0.134
const ORBIT_CLOUD_FLOOR := 0.059
const ORBIT_CLOUD_THICKNESS := 0.029
const SPACE_FADE := Vector2(0.375, 1.0)
const MOLECULAR_SCATTERING := Vector3(0.34, 0.75, 1.52)
const AEROSOL_EXTINCTION := 0.12
# Cloud cover and thickness while no weather is attached.
const CALM_COVER := 0.3

const SUNRISE_SINE := -0.0145
const SUN_ENERGY := 1.62
const SUN_ENERGY_IN_SPACE := 1.38
const SUN_IN_SPACE := Color(1.0, 0.96, 0.90)
const SHADOW_DISTANCE := 90.0
const MAX_BODIES := 8
const POINT_BODY_BRIGHTNESS := 1.6
const NIGHT_FILL := 0.40
const NIGHT_AMBIENT := 0.48
const FOG_PER_METRE := 0.025
const SNOW_HAZE_PER_METRE := 0.04
const FLASH_AMBIENT := 2.4
const LIGHT_OFF_BELOW := 0.004
const RADIANCE_SIZE := Sky.RADIANCE_SIZE_64

# Colours by the sun's elevation in degrees, highest first.
const SUN_STOPS := [
	[24.0, Color(1.00, 0.96, 0.90)],
	[11.0, Color(1.00, 0.89, 0.74)],
	[4.5, Color(1.00, 0.73, 0.45)],
	[0.5, Color(1.00, 0.50, 0.24)],
	[-2.5, Color(0.92, 0.32, 0.18)],
]
const AMBIENT_STOPS := [
	[18.0, Color(0.68, 0.77, 0.90)],
	[6.0, Color(0.76, 0.67, 0.59)],
	[0.0, Color(0.66, 0.50, 0.56)],
	[-4.5, Color(0.46, 0.48, 0.70)],
	[-9.0, Color(0.32, 0.42, 0.66)],
	[-15.0, Color(0.18, 0.24, 0.42)],
	[-24.0, Color(0.11, 0.14, 0.26)],
]
const FILL_STOPS := [
	[14.0, Color(0.64, 0.78, 0.98)],
	[2.0, Color(0.62, 0.66, 0.86)],
	[-6.0, Color(0.44, 0.58, 0.86)],
	[-16.0, Color(0.30, 0.42, 0.70)],
]
const HAZE_STOPS := [
	[14.0, Color(0.68, 0.73, 0.80)],
	[1.0, Color(0.82, 0.60, 0.44)],
	[-6.0, Color(0.30, 0.28, 0.40)],
	[-14.0, Color(0.10, 0.12, 0.19)],
	[-24.0, Color(0.03, 0.04, 0.07)],
]
const ZENITH_STOPS := [
	[18.0, Color(0.13, 0.27, 0.58)],
	[3.0, Color(0.10, 0.19, 0.42)],
	[-4.0, Color(0.05, 0.09, 0.24)],
	[-12.0, Color(0.012, 0.02, 0.06)],
	[-24.0, Color(0.004, 0.007, 0.02)],
]
# Tone values for the web renderer: exposure in red, sky strength in green.
const TONE_STOPS := [
	[12.0, Color(0.78, 0.65, 0.0)],
	[0.0, Color(0.95, 0.85, 0.0)],
	[-12.0, Color(1.18, 1.0, 0.0)],
]

# Unit vector in the world frame pointing to the sun.
var sun_direction := Vector3.UP
# Rotation taking celestial directions into the world frame.
var star_basis := Basis.IDENTITY
# North pole of the Milky Way in the celestial frame.
var galactic_pole := Vector3(-0.198, 0.456, -0.868)
var forced_quality := Quality.UNFORCED
# 0 at night to 1 by day where the viewer stands.
var daylight := 1.0
var world_environment: WorldEnvironment
var sun: DirectionalLight3D
var moonlight: DirectionalLight3D

var _radius := 0.0
var _tall_peaks := false
var _eye := Vector3.ZERO
var _weather: Node
var _tier := Quality.UNFORCED
var _dome: MeshInstance3D
var _aerial: MeshInstance3D
var _dome_material := ShaderMaterial.new()
var _aerial_material := ShaderMaterial.new()
var _radiance_material := ShaderMaterial.new()
var _radiance_key := PackedInt32Array()
var _calm_weather: ImageTexture
var _moon := {}


func _ready() -> void:
	Quality.watch(self, _apply_tier)


func setup(planet_radius: float, tall_peaks := false) -> void:
	_radius = planet_radius
	_tall_peaks = tall_peaks
	_eye = Vector3.UP * planet_radius
	if _dome == null:
		_build()
	_apply_tier()


func set_viewer(camera_position: Vector3) -> void:
	_eye = camera_position


func set_weather(weather: Node) -> void:
	_weather = weather
	for material: ShaderMaterial in [_dome_material, _aerial_material]:
		material.set_shader_parameter("weather_field", weather.field_texture())


# Each body: {name, direction, angular_radius, color, phase, sun_side}.
func set_bodies(bodies: Array) -> void:
	var places := PackedVector4Array()
	var colors := PackedVector4Array()
	var sun_sides := PackedVector3Array()
	_moon = {}
	for body: Dictionary in bodies.slice(0, MAX_BODIES):
		var toward: Vector3 = body.direction.normalized()
		var radius: float = body.angular_radius
		var color: Color = body.color
		var point := POINT_BODY_BRIGHTNESS * (0.3 + 0.7 * float(body.phase))
		places.append(Vector4(toward.x, toward.y, toward.z, radius))
		colors.append(Vector4(color.r, color.g, color.b, point))
		sun_sides.append(_sun_side(body, toward))
		if _moon.is_empty() or radius > _moon.angular_radius:
			_moon = body
	places.resize(MAX_BODIES)
	colors.resize(MAX_BODIES)
	sun_sides.resize(MAX_BODIES)
	_dome_material.set_shader_parameter("body_count", mini(bodies.size(), MAX_BODIES))
	_dome_material.set_shader_parameter("body_places", places)
	_dome_material.set_shader_parameter("body_colors", colors)
	_dome_material.set_shader_parameter("body_sun_sides", sun_sides)


func _process(_delta: float) -> void:
	if _radius <= 0.0:
		return
	if Quality.tier(self, forced_quality) != _tier:
		_apply_tier()
	var view := _view()
	daylight = view.day
	_update_materials(view)
	_update_environment(view)
	_update_sun(view)
	_update_moonlight(view)
	_update_radiance(view)


# The lit side of a body: given, or worked out from its phase so the crescent faces the sun.
func _sun_side(body: Dictionary, toward: Vector3) -> Vector3:
	var given: Vector3 = body.get("sun_side", Vector3.ZERO)
	if given.length_squared() > 0.25:
		return given.normalized()
	var facing := 2.0 * float(body.phase) - 1.0
	var across := (sun_direction - toward * sun_direction.dot(toward)).normalized()
	return (-toward * facing + across * sqrt(maxf(0.0, 1.0 - facing * facing))).normalized()


func _build() -> void:
	var calm := roundi(CALM_COVER * 255.0)
	var texel := PackedByteArray([calm, calm, 0, 0])
	_calm_weather = ImageTexture.create_from_image(
		Image.create_from_data(1, 1, false, Image.FORMAT_RGBA8, texel))
	_build_environment()
	sun = _light("Sun")
	moonlight = _light("Moonlight")
	moonlight.shadow_enabled = false
	moonlight.light_specular = 0.2
	sun.light_specular = 0.6
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 2.0
	dome.radial_segments = 128
	dome.rings = 96
	_dome = _screen_mesh("Dome", dome, _dome_material, -128)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_aerial = _screen_mesh("Aerial", quad, _aerial_material, -127)
	for material: ShaderMaterial in [_dome_material, _aerial_material]:
		material.set_shader_parameter("weather_field", _calm_weather)
		material.set_shader_parameter("cloud_shape", load(CLOUD_SHAPE))
		material.set_shader_parameter("cloud_erosion", load(CLOUD_EROSION))
		material.set_shader_parameter("molecular_scattering", MOLECULAR_SCATTERING)
		material.set_shader_parameter("aerosol_extinction", AEROSOL_EXTINCTION)
	_lay_air(0.0)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_normalized = false
	env.glow_hdr_threshold = 1.45
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.1
	_radiance_material.shader = RADIANCE
	var radiance := Sky.new()
	radiance.sky_material = _radiance_material
	radiance.radiance_size = RADIANCE_SIZE
	radiance.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = radiance
	world_environment = WorldEnvironment.new()
	world_environment.name = "Environment"
	world_environment.environment = env
	add_child(world_environment)


func _light(title: String) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = title
	light.directional_shadow_max_distance = SHADOW_DISTANCE
	light.directional_shadow_blend_splits = false
	light.light_bake_mode = Light3D.BAKE_DISABLED
	add_child(light)
	return light


# A mesh the shader places on screen itself, so it is never culled and casts nothing.
func _screen_mesh(title: String, mesh: Mesh, material: ShaderMaterial,
		priority: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	material.render_priority = priority
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	RenderingServer.instance_set_ignore_culling(node.get_instance(), true)
	return node


func _apply_tier() -> void:
	if _dome == null:
		return
	_tier = Quality.tier(self, forced_quality)
	var plan: Dictionary = TIERS[_tier]
	_dome_material.shader = DOME_LITE if plan.lite else DOME
	if _tall_peaks:
		_aerial_material.shader = AERIAL_LITE_PEAKS if plan.lite else AERIAL_PEAKS
		_aerial_material.set_shader_parameter("planet_radius", _radius)
	else:
		_aerial_material.shader = AERIAL_LITE if plan.lite else AERIAL
	for material: ShaderMaterial in [_dome_material, _aerial_material]:
		material.set_shader_parameter("cloud_steps", plan.cloud_steps)
		material.set_shader_parameter("air_steps", plan.air_steps)
		material.set_shader_parameter("fine_light", plan.fine_light)
	sun.shadow_enabled = plan.shadows
	sun.directional_shadow_mode = plan.shadow_mode
	world_environment.environment.glow_enabled = plan.glow


# Where the viewer is, how high the sun stands there and what the weather overhead does to light.
func _view() -> Dictionary:
	var distance := maxf(_eye.length(), 0.001)
	var up := _eye / distance
	var height := distance / _radius - 1.0
	var space := smoothstep(SPACE_FADE.x, SPACE_FADE.y, height)
	var elevation := up.dot(sun_direction)
	var fade := AERIAL_FADE_PEAKS if _tall_peaks else AERIAL_FADE
	var view := {
		"up": up, "height": height, "space": space, "elevation": elevation,
		"aerial": smoothstep(fade.x, fade.y, height),
		"degrees": rad_to_deg(asin(clampf(elevation, -1.0, 1.0))),
		"day": lerpf(smoothstep(-0.14, 0.22, elevation), 1.0, space),
		"flash": _weather.flash if _weather != null else Vector4.ZERO,
	}
	_add_weather(view)
	return view


# Adds how much the cloud and rain overhead shade the ground and thicken the air.
func _add_weather(view: Dictionary) -> void:
	var wx: Dictionary = _weather.here if _weather != null else {}
	var cover: float = wx.get("cover", CALM_COVER)
	var mass: float = wx.get("mass", CALM_COVER)
	var rain: float = wx.get("rain", 0.0)
	var above_deck := smoothstep(CLOUD_FLOOR - 0.01, CLOUD_FLOOR + 0.03, view.height)
	var overcast: float = (1.0 - view.space) * smoothstep(0.50, 0.98, cover) * (0.35 + 0.65 * mass)
	var rain_shade := overcast * (1.0 - exp(-2.8 * rain)) * (1.0 - above_deck)
	var shaft := 1.0 - cover * (1.0 - exp(-2.8 * mass))
	view["overcast"] = overcast
	view["rain_shade"] = rain_shade
	view["light_factor"] = lerpf(shaft, 1.0, above_deck) * (1.0 - 0.66 * rain_shade)
	view["wet"] = rain + wx.get("snow", 0.0)
	view["fog"] = wx.get("fog", 0.0)
	view["snow_haze"] = wx.get("blizzard", 0.0)


# Sets how high the air and clouds stand: at 0 as seen from the ground, at 1 thin as from orbit.
func _lay_air(orbit: float) -> void:
	var cloud_base := 1.0 + lerpf(CLOUD_FLOOR, ORBIT_CLOUD_FLOOR, orbit)
	var cloud_top := cloud_base + lerpf(CLOUD_THICKNESS, ORBIT_CLOUD_THICKNESS, orbit)
	var air_top := 1.0 + lerpf(AIR_HEIGHT, ORBIT_AIR_HEIGHT, orbit)
	for material: ShaderMaterial in [_dome_material, _aerial_material]:
		material.set_shader_parameter("air_top", air_top)
		material.set_shader_parameter("cloud_base", cloud_base)
		material.set_shader_parameter("cloud_top", cloud_top)


func _update_materials(view: Dictionary) -> void:
	if _tall_peaks:
		_lay_air(smoothstep(ORBIT_FADE.x, ORBIT_FADE.y, view.height))
	var tone := _ramp(TONE_STOPS, view.degrees)
	var energy := lerpf(tone.g, 1.0, view.space)
	var phase: float = _weather.cloud_phase() if _weather != null else 0.0
	for material: ShaderMaterial in [_dome_material, _aerial_material]:
		material.set_shader_parameter("observer", _eye / _radius)
		material.set_shader_parameter("sun_direction", sun_direction)
		material.set_shader_parameter("cloud_phase", phase)
		material.set_shader_parameter("flash", view.flash)
		material.set_shader_parameter("sky_energy", energy)
	_dome_material.set_shader_parameter("star_basis", star_basis)
	_dome_material.set_shader_parameter("galactic_pole", galactic_pole)
	_dome_material.set_shader_parameter("pixel_angle", _pixel_angle())
	_aerial.visible = view.aerial > 0.0
	_aerial_material.set_shader_parameter("coverage", view.aerial)
	_dome.global_position = _eye


func _pixel_angle() -> float:
	var camera := get_viewport().get_camera_3d()
	var height := get_viewport().get_visible_rect().size.y
	if camera == null or height <= 0.0:
		return 0.0015
	return deg_to_rad(camera.fov) / height


func _update_sun(view: Dictionary) -> void:
	var elevation: float = view.elevation
	var color := _ramp(SUN_STOPS, view.degrees).lerp(Color(0.84, 0.89, 0.95), view.rain_shade)
	# Twilight before the first edge of the sun is entirely indirect.
	var risen := smoothstep(SUNRISE_SINE, 0.036, elevation) \
		* lerpf(0.24, 1.0, smoothstep(SUNRISE_SINE, 0.28, elevation))
	var on_ground: float = risen * view.light_factor
	sun.light_color = color.lerp(SUN_IN_SPACE, view.space)
	sun.light_energy = SUN_ENERGY * lerpf(on_ground, SUN_ENERGY_IN_SPACE, view.space)
	if sun.shadow_enabled:
		sun.light_energy *= _shadowed_share(view)
	sun.visible = sun.light_energy > LIGHT_OFF_BELOW
	sun.shadow_opacity = lerpf(lerpf(0.86, 0.36, view.overcast * 0.85), 0.13, view.rain_shade)
	sun.directional_shadow_max_distance = lerpf(SHADOW_DISTANCE,
		(view.height + 1.5) * _radius, view.space)
	sun.global_basis = _facing(-sun_direction)


# The Compatibility renderer adds a shadowed light after display encoding, which over-brightens
# it. This share of the sun's energy lands sunlit ground where a correct sum with ambient would.
func _shadowed_share(view: Dictionary) -> float:
	var env := world_environment.environment
	var ambient := env.ambient_light_energy * env.ambient_light_color.get_luminance()
	var facing := maxf(view.elevation, 0.05)
	var direct: float = sun.light_energy * sun.light_color.get_luminance() * facing
	var ratio := direct / maxf(ambient, 0.001)
	if ratio < 0.001:
		return 1.0
	return pow(sqrt(1.0 + ratio) - 1.0, 2.0) / ratio


# Skylight from overhead at night, leaning toward the largest body when it is up and lit.
func _update_moonlight(view: Dictionary) -> void:
	var up: Vector3 = view.up
	var from := (up * 0.88 + sun_direction * 0.22).normalized()
	var moon_share := 0.0
	if not _moon.is_empty():
		var toward: Vector3 = _moon.direction.normalized()
		moon_share = float(_moon.phase) * smoothstep(-0.05, 0.25, toward.dot(up))
		from = from.lerp(toward, moon_share).normalized()
	var energy := lerpf(NIGHT_FILL, 0.08, view.day) * lerpf(1.0, 0.58, view.overcast)
	energy *= (1.0 - view.space) * lerpf(0.55, 1.0, moon_share)
	moonlight.light_color = _ramp(FILL_STOPS, view.degrees).lerp(
		Color(0.75, 0.81, 0.88), view.rain_shade * view.day)
	moonlight.light_energy = energy + view.flash.w * 0.55
	moonlight.visible = moonlight.light_energy > LIGHT_OFF_BELOW
	moonlight.global_basis = _facing(-from)


func _update_environment(view: Dictionary) -> void:
	var env := world_environment.environment
	var ambient := _ramp(AMBIENT_STOPS, view.degrees)
	var luma := ambient.get_luminance()
	ambient = ambient.lerp(Color(luma * 0.85, luma * 0.92, luma * 1.04), view.overcast * 0.55)
	ambient = ambient.lerp(Color(luma * 0.85, luma * 0.92, luma), view.rain_shade)
	env.ambient_light_color = ambient
	var under_cloud: float = lerpf(1.0, 0.72, view.overcast) * (1.0 - 0.18 * view.rain_shade)
	env.ambient_light_energy = lerpf(NIGHT_AMBIENT, 0.72, view.day) * under_cloud \
		+ view.flash.w * FLASH_AMBIENT
	env.tonemap_exposure = _ramp(TONE_STOPS, view.degrees).r \
		* (1.0 - 0.10 * view.rain_shade * view.day)
	env.glow_intensity = lerpf(0.40, 0.18, view.day)
	var wet: float = view.wet
	var haze := (0.56 * 0.87 + AEROSOL_EXTINCTION + 0.40 * wet + 1.70 * wet * wet) / _radius
	haze += view.fog * FOG_PER_METRE + view.snow_haze * SNOW_HAZE_PER_METRE
	# Near the ground the engine's depth fog is the air; higher up the aerial pass takes over.
	env.fog_density = haze * (1.0 - view.aerial)
	env.fog_light_color = _haze_color(view)


func _haze_color(view: Dictionary) -> Color:
	var haze := _ramp(HAZE_STOPS, view.degrees)
	var grey := haze.get_luminance()
	return haze.lerp(Color(grey * 0.92, grey * 0.97, grey * 1.04), maxf(view.overcast, view.fog))


# Re-renders the reflection sky only when its look has changed by a visible step.
func _update_radiance(view: Dictionary) -> void:
	var horizon := _haze_color(view)
	var zenith := _ramp(ZENITH_STOPS, view.degrees)
	var grey := horizon.get_luminance() * 0.8
	zenith = zenith.lerp(Color(grey, grey * 1.05, grey * 1.12), view.overcast)
	var glow: Color = sun.light_color * sun.light_energy * (1.0 - view.overcast)
	var up: Vector3 = view.up
	var key := PackedInt32Array()
	for value: float in [up.x, up.y, up.z, sun_direction.x, sun_direction.y, sun_direction.z,
			zenith.r, zenith.g, zenith.b, horizon.r, horizon.g, horizon.b, glow.r, glow.g, glow.b]:
		key.append(roundi(value * 40.0))
	if key == _radiance_key:
		return
	_radiance_key = key
	_radiance_material.set_shader_parameter("up", up)
	_radiance_material.set_shader_parameter("zenith", _rgb(zenith))
	_radiance_material.set_shader_parameter("horizon", _rgb(horizon))
	_radiance_material.set_shader_parameter("ground", _rgb(horizon.darkened(0.8)))
	_radiance_material.set_shader_parameter("sun_direction", sun_direction)
	_radiance_material.set_shader_parameter("sun_glow", _rgb(glow))


static func _rgb(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b)


# A basis whose -Z axis points along direction, as a directional light shines.
static func _facing(direction: Vector3) -> Basis:
	var hint := Vector3.UP if absf(direction.y) < 0.96 else Vector3.RIGHT
	return Basis.looking_at(direction, hint)


static func _ramp(stops: Array, x: float) -> Color:
	if x >= stops[0][0]:
		return stops[0][1]
	for i in range(1, stops.size()):
		if x >= stops[i][0]:
			var t: float = (x - stops[i][0]) / (stops[i - 1][0] - stops[i][0])
			return (stops[i][1] as Color).lerp(stops[i - 1][1], t)
	return stops[-1][1]
