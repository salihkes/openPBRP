# Addresses the sphere as six equal-angle cube faces: (face, u, v) with u and v from 0 to 1.
extends RefCounted

const FACE_COUNT := 6
const QUARTER := PI / 4.0
const BEHIND := Vector2(INF, INF)
# Each face's basis: x follows u, y follows v, z is the face's outward normal.
const AXES: Array[Basis] = [
	Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(1, 0, 0)),
	Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(-1, 0, 0)),
	Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)),
	Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0)),
	Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1)),
	Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1)),
]


# The first level of a face's quadtree whose cells are at most this many metres across.
static func level_for(radius: float, metres: float) -> int:
	return maxi(0, ceili(log(radius * PI * 0.5 / metres) / log(2.0)))


static func direction(face: int, u: float, v: float) -> Vector3:
	var a := tan((u * 2.0 - 1.0) * QUARTER)
	var b := tan((v * 2.0 - 1.0) * QUARTER)
	return (AXES[face] * Vector3(a, b, 1.0)).normalized()


static func face_of(dir: Vector3) -> int:
	var size := dir.abs()
	if size.x >= size.y and size.x >= size.z:
		return 0 if dir.x > 0.0 else 1
	if size.y >= size.z:
		return 2 if dir.y > 0.0 else 3
	return 4 if dir.z > 0.0 else 5


# Vector3(u, v, face) of a direction on the face it points through.
static func locate(dir: Vector3) -> Vector3:
	var face := face_of(dir)
	var at := on_face(face, dir)
	return Vector3(at.x, at.y, face)


# A direction's (u, v) on any face, past its edges if need be; BEHIND when it faces away.
static func on_face(face: int, dir: Vector3) -> Vector2:
	var local := dir * AXES[face]
	if local.z <= 0.0001:
		return BEHIND
	return Vector2(
		atan(local.x / local.z) / QUARTER * 0.5 + 0.5,
		atan(local.y / local.z) / QUARTER * 0.5 + 0.5
	)
