# Checks the waterline against a stand-in planet: the sign of submersion and where wakes land.
extends SceneTree

const Planet := preload("res://tests/water/stand_in_planet.gd")
const Water := preload("res://src/water/water.gd")
const SeaPatch := preload("res://src/water/sea_patch.gd")
const Checks := preload("res://tests/support/checks.gd")
const EXPECTED_CHECKS := 700
const TOLERANCE := 1e-3
const SCAN_WAIT_FRAMES := 600

var _check := Checks.new()
var _planet := Planet.new()
var _water := Water.new()


func _initialize() -> void:
	root.add_child(_planet)
	root.add_child(_water)
	_run.call_deferred()


func _run() -> void:
	_water.forced_quality = 0
	_water.setup(_planet)
	_test_submersion()
	_test_wakes()
	await _test_own_sea()
	_test_sea_patch()
	_check.finish(self, "water", EXPECTED_CHECKS)


func _directions(count: int) -> Array:
	var out := []
	for i in count:
		var lat := asin(-1.0 + 2.0 * (i + 0.5) / count)
		var lon := i * 2.399963
		out.append(Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon)))
	return out


func _test_submersion() -> void:
	var wet := 0
	for d: Vector3 in _directions(300):
		var level: float = _planet.water_radius(d)
		if level <= 0.0:
			_test_dry(d)
			continue
		wet += 1
		_check.near(_water.submersion(d * (level - 1.5)), 1.5, "1.5 m under the surface", TOLERANCE)
		_check.near(_water.submersion(d * (level + 2.0)), -2.0, "2 m above the surface", TOLERANCE)
		_check.near(_water.submersion(d * level), 0.0, "zero at the waterline", TOLERANCE)
	_check.ok(wet > 30 and wet < 270, "the stand-in planet has sea and land (%d of 300 wet)" % wet)


func _test_dry(d: Vector3) -> void:
	var on_land: Vector3 = d * _planet.surface_radius(d)
	var in_air: Vector3 = d * (_planet.radius + 50.0)
	_check.same(_water.submersion(on_land), Water.NO_WATER, "dry land reports no water")
	_check.ok(_water.submersion(in_air) < 0.0, "air over land is not under water")


func _test_wakes() -> void:
	var sea := Vector3.ZERO
	var land := Vector3.ZERO
	for d: Vector3 in _directions(300):
		if _planet.water_radius(d) > 0.0:
			sea = d
		else:
			land = d
	_water.add_wake(land * _planet.radius, 0.8)
	_check.ok(_water.wakes().is_empty(), "no wake on dry land")
	_water.add_wake(sea * (_planet.sea_radius - 0.7), 0.8)
	_check.same(_water.wakes().size(), 1, "a wake where a swimmer is")
	var wake := _water.wakes()[0]
	var at := Vector3(wake.x, wake.y, wake.z)
	_check.near(at.length(), _planet.sea_radius, "the wake lies on the surface", TOLERANCE)
	for i in 40:
		_water.add_wake(sea * _planet.sea_radius, 0.5)
	_check.ok(_water.wakes().size() <= Water.TIERS[0].wakes, "old wakes make room for new ones")


func _test_own_sea() -> void:
	var sea: MeshInstance3D = _water.get_node_or_null("Sea")
	_check.ok(sea != null, "a sea is laid when the planet makes none")
	# A scene may hold the water of other planets, which is not ours to dress.
	var foreign := MeshInstance3D.new()
	foreign.mesh = QuadMesh.new()
	foreign.add_to_group(Water.GROUP)
	root.add_child(foreign)
	var lake := MeshInstance3D.new()
	lake.mesh = QuadMesh.new()
	lake.add_to_group(Water.GROUP)
	_planet.add_child(lake)
	_check.ok(lake.material_override != null and lake.material_override == sea.material_override,
		"a surface the planet adds later is dressed at once")
	_water.advance(0.0, Vector3.UP)
	_check.ok(foreign.material_override == null, "water outside our planet is left alone")
	# The water looks for the planet's own surfaces a couple of times a second.
	for i in SCAN_WAIT_FRAMES:
		if _water.get_node_or_null("Sea") == null:
			break
		_water.advance(0.0, Vector3.UP)
		await process_frame
	_check.ok(_water.get_node_or_null("Sea") == null,
		"our own sea leaves once the planet makes its surfaces")


func _test_sea_patch() -> void:
	var mesh := SeaPatch.build(_planet.sea_radius)
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var worst := 0.0
	var lowest := INF
	for v: Vector3 in vertices:
		worst = maxf(worst, absf(v.length() - _planet.sea_radius))
		lowest = minf(lowest, v.y)
	var faces := indices.size() / 3
	var outward := 0
	for i in range(0, indices.size(), 3):
		var corners := [vertices[indices[i]], vertices[indices[i + 1]], vertices[indices[i + 2]]]
		var face := Plane(corners[0], corners[1], corners[2])
		outward += 1 if face.normal.dot(corners[0] + corners[1] + corners[2]) >= 0.0 else 0
	_check.same(outward, faces, "every face of the sea fronts outward")
	_check.ok(worst < TOLERANCE, "every vertex of the sea lies on the sea sphere")
	_check.ok(lowest < -_planet.sea_radius + TOLERANCE, "the sea reaches the planet's far side")
