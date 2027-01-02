# Where a world's sky comes from: Earth's ephemeris, or the star system its server describes.
extends RefCounted

const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const SystemSky := preload("res://src/galaxy/system_sky.gd")
const SKY := "sky"

# The described system's sky; null under Earth's.
var _system: SystemSky


# catalog is the server's, from its manifest: its `sky`, if it has one, describes the system.
func _init(catalog: Dictionary) -> void:
	var described: Variant = catalog.get(SKY)
	if described is Dictionary:
		_system = SystemSky.new(described)


func is_earth() -> bool:
	return _system == null


# Unit vector to the sun in the planet's own frame, for a clock in Unix seconds.
func sun_direction(clock: float) -> Vector3:
	return Ephemeris.sun_direction(clock) if _system == null else _system.sun_direction(clock)


# Rotation taking celestial directions to the planet's own frame.
func star_basis(clock: float) -> Basis:
	return Ephemeris.star_basis(clock) if _system == null else _system.star_basis(clock)


# The other bodies in the sky, as sky.gd's set_bodies() takes them. Read only.
func sky_bodies(clock: float) -> Array[Dictionary]:
	return Ephemeris.sky_bodies(clock) if _system == null else _system.sky_bodies(clock)


# Gives a sky and a weather what another system changes for good: the band of stars and the
# length of the day. Under Earth's sky both keep their own.
func settle(sky: Node, weather: Node) -> void:
	if _system == null:
		return
	sky.galactic_pole = _system.band_axis()
	if "sun_color" in sky:
		sky.sun_color = _system.star_color()
	if "solar_day_seconds" in weather:
		weather.solar_day_seconds = _system.solar_day_seconds()


# Gives a sky what another system's star changes as its year goes: how wide it stands in the
# sky. Earth's sun keeps the sky's own size.
func tend(sky: Node, clock: float) -> void:
	if _system != null and "sun_angular_radius" in sky:
		sky.sun_angular_radius = _system.sun_angular_radius(clock)
