# Sphere maths for any planet: directions, tangent frames and the flat-to-round map.
extends RefCounted

const POLE_LIMIT := 0.999999
const SMALL := 1.0e-9
const TRUE_LIMIT := 1.0e-8


# Latitude and longitude in degrees, east positive; longitude 0 faces +Z and 90 east faces +X.
static func direction(latitude: float, longitude: float) -> Vector3:
	var lat := deg_to_rad(latitude)
	var lon := deg_to_rad(longitude)
	return Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))


# Vector2(latitude, longitude) in degrees.
static func coordinates(dir: Vector3) -> Vector2:
	dir = dir.normalized()
	return Vector2(rad_to_deg(asin(clampf(dir.y, -1.0, 1.0))), rad_to_deg(atan2(dir.x, dir.z)))


static func up(center: Vector3, position: Vector3) -> Vector3:
	var out := position - center
	return out.normalized() if out.length_squared() > SMALL else Vector3.UP


static func east(dir: Vector3) -> Vector3:
	if absf(dir.y) > POLE_LIMIT:
		return Vector3.RIGHT
	return Vector3.UP.cross(dir).normalized()


static func north(dir: Vector3) -> Vector3:
	return dir.cross(east(dir)).normalized()


# Upright basis at dir facing heading: x is right, y is up, -z is forward.
static func basis(dir: Vector3, heading: float) -> Basis:
	var forward := north(dir) * cos(heading) + east(dir) * sin(heading)
	return Basis(forward.cross(dir), dir, -forward)


# Radians clockwise from north of a facing vector seen from above dir.
static func heading(dir: Vector3, forward: Vector3) -> float:
	return atan2(forward.dot(east(dir)), forward.dot(north(dir)))


# The upright basis at dir that keeps as much of an existing basis's facing as it can.
static func upright(dir: Vector3, from: Basis) -> Basis:
	var forward := (-from.z).slide(dir)
	if forward.length_squared() < SMALL:
		forward = from.y.slide(dir)
	if forward.length_squared() < SMALL:
		return basis(dir, 0.0)
	return basis(dir, heading(dir, forward))


# Maps flat metres (x and z along the frame's tangents, y above the ground) onto the sphere.
# The frame's y axis is the unit direction of the flat origin.
static func point(center: Vector3, radius: float, frame: Basis, flat: Vector3) -> Vector3:
	var across := Vector3(flat.x, 0.0, flat.z)
	var arc := across.length()
	var angle := clampf(arc / radius, 0.0, PI)
	var along := across / arc if arc > SMALL else Vector3.RIGHT
	var out := Vector3.UP * cos(angle) + along * sin(angle)
	return center + frame * out * (radius + flat.y)


# The flat metres that point() maps to a world position.
static func unproject(center: Vector3, radius: float, frame: Basis, at: Vector3) -> Vector3:
	var local := frame.inverse() * (at - center)
	var across := Vector3(local.x, 0.0, local.z)
	var reach := across.length()
	var along := across / reach if reach > SMALL else Vector3.ZERO
	return along * (radius * atan2(reach, local.y)) + Vector3.UP * (local.length() - radius)


# Carries a vector from one unit direction to another without twisting it.
static func transport(vector: Vector3, from: Vector3, to: Vector3) -> Vector3:
	var axis := from.cross(to)
	if axis.length_squared() < SMALL:
		return vector
	return vector.rotated(axis.normalized(), from.angle_to(to))


# The unit direction reached by walking arc metres from dir along a tangent vector.
static func walk(dir: Vector3, tangent: Vector3, arc: float, radius: float) -> Vector3:
	var along := tangent.slide(dir)
	if along.length_squared() < SMALL:
		return dir
	var angle := arc / radius
	return (dir * cos(angle) + along.normalized() * sin(angle)).normalized()


# Great-circle metres between two unit directions.
static func distance(radius: float, a: Vector3, b: Vector3) -> float:
	return radius * a.angle_to(b)


# North that stays true to within a hand's breadth of the pole, where north() has given up.
static func true_north(dir: Vector3) -> Vector3:
	var toward := Vector3.UP - dir * dir.y
	if toward.length_squared() < TRUE_LIMIT:
		toward = Vector3.BACK - dir * dir.z
	return toward.normalized()


static func true_east(dir: Vector3) -> Vector3:
	return true_north(dir).cross(dir)


# Radians clockwise from true north of a facing vector seen from above dir.
static func true_heading(dir: Vector3, forward: Vector3) -> float:
	return atan2(forward.dot(true_east(dir)), forward.dot(true_north(dir)))


# The level unit vector at dir that faces a true heading.
static func true_forward(dir: Vector3, heading_from_north: float) -> Vector3:
	return true_north(dir) * cos(heading_from_north) + true_east(dir) * sin(heading_from_north)


# The level part of a vector at dir, of unit length; fallback serves when it stands upright.
static func level(vector: Vector3, dir: Vector3, fallback: Vector3) -> Vector3:
	var flat := vector - dir * vector.dot(dir)
	if flat.length_squared() < TRUE_LIMIT:
		flat = fallback - dir * fallback.dot(dir)
	if flat.length_squared() < TRUE_LIMIT:
		return true_north(dir)
	return flat.normalized()


# Upright basis at dir facing along a vector: x is right, y is up, -z is forward.
static func basis_along(dir: Vector3, forward: Vector3) -> Basis:
	var ahead := level(forward, dir, true_north(dir))
	return Basis(ahead.cross(dir), dir, -ahead)


# transport() for a facing: the result is level at the new direction and of unit length.
static func carry(facing: Vector3, from: Vector3, to: Vector3) -> Vector3:
	var moved := facing
	if from.dot(to) > -POLE_LIMIT:
		moved = Quaternion(from, to) * facing
	return level(moved, to, facing)
