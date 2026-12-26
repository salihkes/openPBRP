# The real figures of whatever is selected on the map, as lines of plain text.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const SolFile := preload("res://src/galaxy/sol_file.gd")
const StarCatalog := preload("res://src/galaxy/star_catalog.gd")
const Model := preload("res://src/galaxy/map_model.gd")
const Units := preload("res://src/galaxy/map_units.gd")

const EARTHS := "Earth's"
const SUNS := "the Sun's"


static func describe(model: Model, key: String, clock: float) -> String:
	var thing: Dictionary = model.things[key]
	var lines := PackedStringArray([thing["name"]])
	match thing["kind"]:
		Model.KIND_SUN:
			_describe_sun(lines, thing["data"])
		Model.KIND_PLANET, Model.KIND_MOON:
			_describe_body(lines, thing["data"], clock)
		Model.KIND_STAR:
			_describe_star(lines, thing["data"])
		Model.KIND_SYSTEM:
			_describe_system(lines, thing["data"])
		Model.KIND_EXOPLANET:
			_describe_exoplanet(lines, thing["data"], model.things[thing["parent"]]["name"])
	return "\n".join(lines)


static func _describe_sun(lines: PackedStringArray, data: Dictionary) -> void:
	lines.append("Star, type %s" % data["spectral_type"])
	var planets := 0
	for id in Ephemeris.body_ids():
		planets += int(Ephemeris.body(id)["parent"] == Ephemeris.SUN)
	lines.append("Planets: %d" % planets)
	_append_bulk(lines, data)
	lines.append("Turns once in %s" % _spin_period(data))
	var centre: Dictionary = StarCatalog.galactic_center
	if not centre.is_empty():
		lines.append("From the galactic centre: %s ly" % Units.figure(centre["distance_ly"]))


static func _describe_body(lines: PackedStringArray, data: Dictionary, clock: float) -> void:
	var id: String = data["id"]
	var around: Dictionary = Ephemeris.body(data["parent"])
	var role := "Moon of" if id == Ephemeris.MOON else "Planet of the"
	lines.append("%s %s" % [role, around["name"]])
	var here := Ephemeris.body_position(id, clock)
	var earth := Ephemeris.body_position(Ephemeris.EARTH, clock)
	lines.append("From the Sun now: %s" % Units.distance(SpaceMath.length(here)))
	if id != Ephemeris.EARTH:
		lines.append("From Earth now: %s" % Units.distance(SpaceMath.distance(here, earth)))
	_append_orbit(lines, data, clock)
	_append_bulk(lines, data)
	var spin: float = data["rotation_hours"]
	var sense := " (backwards)" if spin < 0.0 else ""
	lines.append("Turns once in %s%s" % [_spin_period(data), sense])
	lines.append("Axial tilt: %s deg" % Units.figure(data["axial_tilt_deg"]))


static func _spin_period(data: Dictionary) -> String:
	return Units.period(absf(data["rotation_hours"]) / SpaceMath.HOURS_PER_DAY)


# The Moon's orbit is given as mean figures, a planet's as elements that drift.
static func _append_orbit(lines: PackedStringArray, data: Dictionary, clock: float) -> void:
	var mean: Dictionary = data["mean_orbit"]
	if not mean.is_empty():
		_append_mean_orbit(lines, mean)
		return
	var orbit := SolFile.orbit_at(data["elements"], Ephemeris.julian_centuries(clock))
	lines.append("Orbit: %s, every %s" % [Units.distance(orbit[SolFile.SEMI_MAJOR]),
			Units.period(data["orbit_period_days"])])
	lines.append("Eccentricity: %s" % Units.figure(orbit[SolFile.ECCENTRICITY]))
	lines.append("Tilt to the ecliptic: %s deg" % Units.figure(
			absf(rad_to_deg(orbit[SolFile.INCLINATION]))))


static func _append_mean_orbit(lines: PackedStringArray, mean: Dictionary) -> void:
	lines.append("Orbit: %s km, every %s" % [
			Units.figure(mean.get("semi_major_axis_km", 0.0)),
			Units.period(mean.get("sidereal_period_days", 0.0))])
	lines.append("Eccentricity: %s" % Units.figure(mean.get("eccentricity", 0.0)))
	lines.append("Tilt to the ecliptic: %s deg"
			% Units.figure(mean.get("inclination_deg", 0.0)))


static func _append_bulk(lines: PackedStringArray, data: Dictionary) -> void:
	var earth := Ephemeris.body(Ephemeris.EARTH)
	var radius := "%s km" % Units.figure(float(data["radius_m"]) / SpaceMath.KILOMETRE)
	if data["id"] == Ephemeris.EARTH:
		lines.append("Radius: " + radius)
		lines.append("Mass: %s kg" % String.num_scientific(data["mass_kg"]))
	else:
		lines.append("Radius: %s (%s)" % [radius,
				Units.multiple(data["radius_m"], earth["radius_m"], EARTHS)])
		lines.append("Mass: %s" % Units.multiple(data["mass_kg"], earth["mass_kg"], EARTHS))
	var gravity: float = data["gm"] / (float(data["radius_m"]) * float(data["radius_m"]))
	lines.append("Surface gravity: %s m/s2" % Units.figure(gravity))


static func _append_sky_place(lines: PackedStringArray, data: Dictionary) -> void:
	var galactic := Ephemeris.equatorial_to_galactic(data["ra_deg"], data["dec_deg"])
	lines.append("Right ascension %.2f deg, declination %.2f deg" % [
			data["ra_deg"], data["dec_deg"]])
	lines.append("Galactic longitude %.2f deg, latitude %.2f deg" % [galactic.x, galactic.y])


static func _describe_star(lines: PackedStringArray, data: Dictionary) -> void:
	if not (data["designation"] as String).is_empty():
		lines.append(data["designation"])
	lines.append("Star, type %s (%s)" % [data["spectral_type"], data["id"]])
	lines.append("Distance: %s ly" % Units.figure(data["distance_ly"]))
	lines.append("Light left it %s years ago" % Units.figure(data["distance_ly"]))
	lines.append("Apparent magnitude: %s" % Units.figure(data["magnitude"]))
	_append_sky_place(lines, data)


static func _describe_system(lines: PackedStringArray, data: Dictionary) -> void:
	var type: String = data["spectral_type"]
	var heat := "%s K" % Units.figure(data["teff_k"])
	var star := heat if type.is_empty() else "type %s, %s" % [type, heat]
	lines.append("Star with planets, %s" % star)
	if data["circumbinary"]:
		lines.append("Two stars; the planets circle both")
	elif data["star_count"] > 1:
		lines.append("One of %d stars in its system" % data["star_count"])
	lines.append("Distance: %s ly" % Units.figure(data["distance_ly"]))
	lines.append("Apparent magnitude: %s" % Units.figure(data["magnitude"]))
	if data["radius_suns"] > 0.0 and data["mass_suns"] > 0.0:
		lines.append("Radius %s, mass %s" % [Units.multiple(data["radius_suns"], 1.0, SUNS),
				Units.multiple(data["mass_suns"], 1.0, SUNS)])
	lines.append("Known planets: %d" % (data["planets"] as Array).size())
	_append_sky_place(lines, data)


static func _describe_exoplanet(lines: PackedStringArray, data: Dictionary, host: String) -> void:
	lines.append("Planet of %s, found in %d" % [host, data["discovered"]])
	lines.append("Orbit: %s, every %s" % [Units.distance(data["semi_major_m"]),
			Units.period(data["period_days"])])
	var shape := "not measured"
	if data["eccentricity_known"]:
		shape = Units.figure(data["eccentricity"])
	lines.append("Eccentricity: %s" % shape)
	if data["radius_earths"] > 0.0:
		lines.append("Radius: %s" % Units.multiple(data["radius_earths"], 1.0, EARTHS))
	if data["equilibrium_temp_k"] > 0.0:
		lines.append("Equilibrium temperature: %s K" % Units.figure(data["equilibrium_temp_k"]))
	if data["inclination_known"]:
		lines.append("Orbit tilt to our line of sight: %s deg"
				% Units.figure(data["inclination_deg"]))
	lines.append("Size, shape, period and timing are measured. How the orbit is turned on "
			+ "the sky is not, so it is drawn with its node due east.")
