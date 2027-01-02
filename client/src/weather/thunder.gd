# Lightning and thunder over a storm, from the shared clock and in the planet's frame.
extends Node3D

const SkyScript := preload("res://src/sky/sky.gd")
const Place := preload("res://src/sky/place.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const WorldBus := preload("res://src/sound/world_bus.gd")
const BOLT := preload("res://src/weather/thunder.gdshader")
const CLIPS := ["res://content/sky/thunder_near_a.res", "res://content/sky/thunder_near_b.res",
	"res://content/sky/thunder_far.res"]
const SLOT := 11.0
const DURATION := 0.43
const PATCH := 0.1
const SOUND_SPEED_AT_ZERO := 331.3
const DRAW_ORDER := -81
# Metres over which the peal is heard at full strength, and at all.
const PEAL_UNIT_SIZE := 170.0
const PEAL_REACH := 2700.0

# Lightning for the cloud shader: xyz in planet radii, w brightness.
var flash := Vector4.ZERO

var _radius := 0.0
var _placed := Transform3D.IDENTITY
var _unit := 1.0
var _bolt := MeshInstance3D.new()
var _glow := OmniLight3D.new()
var _peal := AudioStreamPlayer3D.new()
var _material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _clips := []
var _last_clock := -INF
var _age := INF
var _strength := 0.0
var _cooldown := 8.0
var _echo := 0.14
var _afterglow := 0.25
var _cloud_gain := 0.0
var _delay := -1.0
var _voice := 0
var _flash_point := Vector3.ZERO
var _slot := 0
var _grid := Vector3i.ZERO
var _due := INF
var _gate := 0.0
var _key := 0
var _cell := Vector3.UP


func setup(planet_radius: float) -> void:
	_radius = planet_radius
	_material.shader = BOLT
	_material.render_priority = DRAW_ORDER
	WebFrame.tell(_material)
	_bolt.name = "Bolt"
	_bolt.material_override = _material
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.hide()
	add_child(_bolt)
	_glow.name = "ReturnStroke"
	_glow.light_color = Color("c5d6ff")
	_glow.omni_attenuation = 0.8
	_glow.light_specular = 0.26
	_glow.omni_range = planet_radius * SkyScript.CLOUD_FLOOR * 1.85
	_glow.hide()
	add_child(_glow)
	_peal.name = "Peal"
	_peal.bus = WorldBus.ensure()
	_peal.unit_size = PEAL_UNIT_SIZE
	_peal.max_distance = PEAL_REACH
	_peal.max_db = -10.0
	add_child(_peal)
	for path: String in CLIPS:
		_clips.append(load(path))


# wx is the weather where the viewer stands; daylight runs from 0 at night to 1 by day.
func update(delta: float, clock: float, eye: Vector3, wx: Dictionary, daylight: float) -> void:
	_follow_place()
	var previous := _last_clock
	_last_clock = clock
	# A jump in the clock never replays the strokes it skipped.
	if not is_finite(previous) or clock < previous or clock - previous > SLOT * 2.0:
		_quench()
		return
	if is_finite(_age):
		_age += maxf(0.0, delta)
	if wx.thunder > 0.0 and clock > previous:
		_consider(previous, clock, eye, wx, daylight)
	if not is_finite(_age):
		return
	_sound()
	_light()


# Takes up where the planet now sits: the engine wants these lengths in the scene's units.
func _follow_place() -> void:
	var placed := Place.frame(self)
	if placed == _placed:
		return
	_placed = placed
	_unit = Place.unit(placed)
	Place.tell(_material, placed)
	_glow.omni_range = _radius * SkyScript.CLOUD_FLOOR * 1.85 * _unit
	_peal.unit_size = PEAL_UNIT_SIZE * _unit
	_peal.max_distance = PEAL_REACH * _unit


func _quench() -> void:
	flash = Vector4.ZERO
	_age = INF
	_due = INF
	_delay = -1.0
	_bolt.hide()
	_glow.hide()


# Light and sound run in real time once a stroke of the shared schedule has come due.
func _consider(previous: float, clock: float, eye: Vector3, wx: Dictionary,
		daylight: float) -> void:
	var slot := floori(clock / SLOT)
	var up := eye.normalized()
	_schedule(slot, up)
	if _due > clock and previous < slot * SLOT:
		_schedule(slot - 1, up)
	if previous < _due and clock >= _due and _gate < wx.thunder and _age > _cooldown:
		_discharge(eye, wx, daylight)


# The stroke of one slot of the clock over the patch of ground under up, the same for every
# client there: when it is due, how strong a storm it needs (gate), its seed and its patch.
static func stroke(slot: int, up: Vector3) -> Dictionary:
	var grid := Vector3i((up / PATCH).round())
	var patch := (grid.x * 73856093) ^ (grid.y * 19349663) ^ (grid.z * 83492791)
	var key := (patch ^ (slot * 2654435761)) & 0x7fffffff
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	var due := (slot + 0.24 + 0.52 * rng.randf()) * SLOT
	var gate := (posmod(slot + patch, 4) + rng.randf()) * 0.25
	return {"due": due, "gate": gate, "key": key, "grid": grid}


func _schedule(slot: int, up: Vector3) -> void:
	var next := stroke(slot, up)
	if _slot == slot and next.grid == _grid and is_finite(_due):
		return
	_grid = next.grid
	_cell = Vector3(_grid).normalized()
	_key = next.key
	_due = next.due
	_gate = next.gate
	_slot = slot


func _discharge(eye: Vector3, wx: Dictionary, daylight: float) -> void:
	_rng.seed = _key
	_age = 0.0
	_strength = lerpf(0.56, 1.0, wx.thunder)
	var base: float = SkyScript.CLOUD_FLOOR
	var top := base + 0.33 * SkyScript.CLOUD_THICKNESS
	var right := _cell.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = _cell.cross(Vector3.RIGHT)
	right = right.normalized().rotated(_cell, _rng.randf() * TAU)
	var ground := _cell.rotated(right, _rng.randf_range(0.79, 1.74) * base)
	var axis := ground.cross(right)
	var source := ground.rotated(axis, _rng.randf_range(-0.28, 0.28) * base)
	var cloud := source * (1.0 + top) * _radius
	var strike := ground * _radius
	_flash_point = source * (1.0 + top)
	_bolt.position = strike
	_bolt.mesh = _channel(cloud - strike, right, axis)
	_glow.position = strike.lerp(cloud, 0.62)
	_peal.position = strike.lerp(cloud, 0.2)
	var distance := eye.distance_to(_peal.position)
	_delay = distance / clampf(SOUND_SPEED_AT_ZERO + 0.606 * wx.temperature, 280.0, 390.0)
	var far := smoothstep(88.0, 670.0, distance)
	_voice = 2 if far > 0.46 else _rng.randi_range(0, 1)
	_peal.volume_db = lerpf(-15.0, -9.0, wx.thunder)
	_peal.pitch_scale = _rng.randf_range(0.88, 1.06) - 0.10 * far
	# The cloud integrator amplifies scattering, so its share of the flash stays small.
	_cloud_gain = lerpf(0.046, 0.122, daylight)
	_echo = _rng.randf_range(0.10, 0.18)
	_afterglow = _rng.randf_range(0.08, 0.23)
	_cooldown = 7.5 + _rng.randf_range(0.0, 7.0) + 20.0 * (1.0 - wx.thunder)


func _sound() -> void:
	if _delay < 0.0:
		return
	_delay -= get_process_delta_time()
	if _delay > 0.0:
		return
	_delay = -1.0
	_peal.stream = _clips[_voice]
	_peal.play()


# One return stroke with a soft echo; the forks cool sooner than the trunk and the cloud.
func _light() -> void:
	var level := 0.0
	if _age < DURATION:
		var echo := _afterglow * exp(-pow((_age - _echo) / 0.045, 2.0))
		level = minf(1.0, _strength * (exp(-maxf(0.0, _age - 0.029) * 14.0) + echo))
	_bolt.visible = level > 0.0
	_glow.visible = level > 0.0
	# The engine dims a light by its distance in the scene's units, raised to its attenuation.
	_glow.light_energy = level * clampf(
		13.0 * pow(_glow.omni_range / _unit / 120.0, 0.6), 7.0, 27.0) \
		* pow(_unit, _glow.omni_attenuation)
	_material.set_shader_parameter("flash", level)
	_material.set_shader_parameter("age", _age)
	var glow := level * _cloud_gain
	var at := _flash_point
	flash = Vector4(at.x, at.y, at.z, glow) if glow > 0.0 else Vector4.ZERO


func _fork(start: Vector3, end: Vector3, side: Vector3, other: Vector3,
		steps: int) -> PackedVector3Array:
	var path := PackedVector3Array([start, end])
	var amplitude := start.distance_to(end) * 0.115
	for level in steps:
		var finer := PackedVector3Array([path[0]])
		for j in range(1, path.size()):
			var deviation := side * _rng.randf_range(-1.0, 1.0)
			deviation += other * _rng.randf_range(-1.0, 1.0)
			finer.append((path[j - 1] + path[j]) * 0.5 + deviation * amplitude)
			finer.append(path[j])
		path = finer
		amplitude *= 0.59
	return path


func _ribbon(mesh: SurfaceTool, path: PackedVector3Array, start_width: float,
		end_width: float) -> void:
	var trunk := start_width > 1.0
	for i in range(1, path.size()):
		for corner: int in [0, 1, 2, 2, 1, 3]:
			var j: int = i - 1 + (corner >> 1)
			var tangent := path[mini(path.size() - 1, j + 1)] - path[maxi(0, j - 1)]
			var t := float(j) / (path.size() - 1)
			# The first metres dissolve into the cloud instead of ending against the sky.
			mesh.set_uv2(Vector2(smoothstep(0.0, 0.11, t) if trunk else 1.0,
				0.0 if trunk else 0.31 + t * 0.69))
			mesh.set_normal(tangent.normalized())
			var side := -1.0 if (corner & 1) == 0 else 1.0
			mesh.set_uv(Vector2(side, lerpf(start_width, end_width, t)))
			mesh.add_vertex(path[j])


func _channel(head: Vector3, right: Vector3, across: Vector3) -> Mesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var main := _fork(head, Vector3.ZERO, right, across, 6)
	_ribbon(mesh, main, 1.15, 0.84)
	for i in _rng.randi_range(7, 10):
		_branch(mesh, main, i, head, right, across)
	return mesh.commit()


# One fork off the main channel; every third fork is long and carries three twigs.
func _branch(mesh: SurfaceTool, main: PackedVector3Array, i: int, head: Vector3,
		right: Vector3, across: Vector3) -> void:
	var is_long := i % 3 == 0
	var p := main[_rng.randi_range(5, 43)]
	var turn := i * 2.4 + _rng.randf_range(-0.45, 0.45)
	var spread := right.rotated(head.normalized(), turn)
	var reach := Vector2(0.24, 0.53) if is_long else Vector2(0.09, 0.29)
	var extension := _rng.randf_range(reach.x, reach.y)
	var tip := p - head * _rng.randf_range(0.09, 0.28) + spread * head.length() * extension
	var branch := _fork(p, tip, right, across, 4)
	_ribbon(mesh, branch, 0.72, 0.16)
	for j in (3 if is_long else 1):
		_twig(mesh, branch, spread, head, right, across)


func _twig(mesh: SurfaceTool, branch: PackedVector3Array, spread: Vector3, head: Vector3,
		right: Vector3, across: Vector3) -> void:
	var twig := branch[_rng.randi_range(4, 12)]
	var later := spread.rotated(head.normalized(), _rng.randf_range(-1.4, 1.4))
	var span := later * head.length()
	var end := twig + span * _rng.randf_range(0.06, 0.15) - head * 0.115
	_ribbon(mesh, _fork(twig, end, right, across, 3), 0.43, 0.09)
