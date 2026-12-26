# The flat-to-round map of a seated scene: points, normals, tangents and rigid frames.
extends RefCounted

const NEAR_AXIS := 0.0001


# Maps a point of the seated frame (origin on the ground, +Y up) onto a sphere of radius r.
static func bend_point(v: Vector3, r: float) -> Vector3:
	return bend_frame(v, r) * Vector3(0.0, r + v.y, 0.0) - Vector3(0.0, r, 0.0)


# The turn the ground makes between the origin and v.
static func bend_frame(v: Vector3, r: float) -> Basis:
	var reach := Vector2(v.x, v.z).length()
	if reach < NEAR_AXIS:
		return Basis.IDENTITY
	return Basis(Vector3(v.z / reach, 0.0, -v.x / reach), reach / r)


# Level axes at v before the bend: x points away from the origin, y up, z sideways.
static func polar_axes(v: Vector3) -> Basis:
	var reach := Vector2(v.x, v.z).length()
	if reach < NEAR_AXIS:
		return Basis.IDENTITY
	var out := Vector3(v.x / reach, 0.0, v.z / reach)
	return Basis(out, Vector3.UP, Vector3(-out.z, 0.0, out.x))


# How much the bend stretches each polar axis at v. A direction lying in a surface is carried
# by the turn times this stretch; a surface normal by the turn divided by it.
static func bend_stretch(v: Vector3, r: float) -> Vector3:
	var reach := Vector2(v.x, v.z).length()
	var lift := (r + v.y) / r
	if reach < NEAR_AXIS:
		return Vector3(lift, 1.0, lift)
	return Vector3(lift, 1.0, sin(reach / r) * (r + v.y) / reach)


# Where a rigid thing standing at xf in the seated frame stands after the bend.
static func bend_transform(xf: Transform3D, r: float) -> Transform3D:
	return Transform3D(bend_frame(xf.origin, r) * xf.basis, bend_point(xf.origin, r))
