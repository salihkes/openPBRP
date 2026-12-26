"""Triangle meshes as (rows, index) arrays: welding, cutting, simplifying and ordering them."""

import ctypes

import numpy as np
from meshoptimizer._loader import lib

# The columns of a vertex's row of float32 numbers; three indices make a triangle.
POSITION = slice(0, 3)
NORMAL = slice(3, 6)
TANGENT = slice(6, 10)
COLOUR = slice(10, 14)
UV = slice(14, 16)
ROW_WIDTH = 16
ROW_BYTES = ROW_WIDTH * 4
ERROR_ABSOLUTE = 1 << 2
PRUNE = 1 << 3
# How much a change of normal or of shade counts against moving a vertex, beside a metre.
ATTRIBUTE_WEIGHTS = np.array([0.5, 0.5, 0.5, 0.2, 0.2, 0.2], dtype=np.float32)
ATTRIBUTES = slice(3, 9)
# An odd multiplier that scatters consecutive numbers evenly over 32 bits.
SPREAD = 2654435761

_SIZE = ctypes.c_size_t
_POINTER = ctypes.c_void_p
lib.meshopt_generateVertexRemap.restype = _SIZE
lib.meshopt_generateVertexRemap.argtypes = [_POINTER, _POINTER, _SIZE, _POINTER, _SIZE, _SIZE]
lib.meshopt_remapVertexBuffer.restype = None
lib.meshopt_remapVertexBuffer.argtypes = [_POINTER, _POINTER, _SIZE, _SIZE, _POINTER]
lib.meshopt_remapIndexBuffer.restype = None
lib.meshopt_remapIndexBuffer.argtypes = [_POINTER, _POINTER, _SIZE, _POINTER]
lib.meshopt_optimizeVertexCache.restype = None
lib.meshopt_optimizeVertexCache.argtypes = [_POINTER, _POINTER, _SIZE, _SIZE]
lib.meshopt_optimizeVertexFetchRemap.restype = _SIZE
lib.meshopt_optimizeVertexFetchRemap.argtypes = [_POINTER, _POINTER, _SIZE, _SIZE]
lib.meshopt_simplify.restype = _SIZE
lib.meshopt_simplify.argtypes = [
    _POINTER, _POINTER, _SIZE, _POINTER, _SIZE, _SIZE, _SIZE, ctypes.c_float, ctypes.c_uint,
    _POINTER,
]
lib.meshopt_simplifyWithAttributes.restype = _SIZE
lib.meshopt_simplifyWithAttributes.argtypes = [
    _POINTER, _POINTER, _SIZE, _POINTER, _SIZE, _SIZE, _POINTER, _SIZE, _POINTER, _SIZE, _POINTER,
    _SIZE, ctypes.c_float, ctypes.c_uint, _POINTER,
]
lib.meshopt_simplifySloppy.restype = _SIZE
lib.meshopt_simplifySloppy.argtypes = [
    _POINTER, _POINTER, _SIZE, _POINTER, _SIZE, _SIZE, _SIZE, ctypes.c_float, _POINTER,
]


def empty():
    return np.zeros((0, ROW_WIDTH), dtype=np.float32), np.zeros(0, dtype=np.uint32)


def triangle_count(mesh):
    return len(mesh[1]) // 3


def join(meshes):
    """One mesh holding every triangle of the given meshes."""
    meshes = [mesh for mesh in meshes if len(mesh[1])]
    if not meshes:
        return empty()
    starts = np.cumsum([0] + [len(rows) for rows, _ in meshes[:-1]])
    rows = np.vstack([rows for rows, _ in meshes])
    index = [index + start for (_, index), start in zip(meshes, starts, strict=True)]
    return rows, np.concatenate(index).astype(np.uint32)


def pick(mesh, keep):
    """The triangles marked in keep, with only the vertices they use."""
    rows, index = mesh
    index = index.reshape(-1, 3)[keep].reshape(-1)
    return _compact(rows, index)


def weld(mesh, columns=slice(0, ROW_WIDTH)):
    """Merges vertices whose chosen columns are equal; the first of each keeps its whole row."""
    rows, index = mesh
    if not len(index):
        return empty()
    keys = np.ascontiguousarray(rows[:, columns]) + np.float32(0.0)
    remap = np.zeros(len(rows), dtype=np.uint32)
    count = lib.meshopt_generateVertexRemap(
        remap.ctypes.data, index.ctypes.data, len(index), keys.ctypes.data, len(keys),
        keys.shape[1] * 4,
    )
    rows, index = _remapped(rows, index, remap, count)
    return rows, _without_slivers(index)


def simplify(mesh, error):
    """Fewer triangles, none moved more than error metres, small loose parts dropped."""
    rows, index = weld(mesh)
    if not len(index):
        return empty()
    positions = np.ascontiguousarray(rows[:, POSITION])
    attributes = np.ascontiguousarray(rows[:, ATTRIBUTES])
    out = np.zeros(len(index), dtype=np.uint32)
    count = lib.meshopt_simplifyWithAttributes(
        out.ctypes.data, index.ctypes.data, len(index), positions.ctypes.data, len(rows), 12,
        attributes.ctypes.data, attributes.shape[1] * 4, ATTRIBUTE_WEIGHTS.ctypes.data,
        len(ATTRIBUTE_WEIGHTS), None, 0, error, ERROR_ABSOLUTE | PRUNE, None,
    )
    return _compact(rows, out[:count])


def outline(mesh, error):
    """The shape alone, none of it moved more than error metres: for what is seen from far away."""
    rows, index = weld(mesh, POSITION)
    if not len(index):
        return empty()
    positions = np.ascontiguousarray(rows[:, POSITION])
    out = np.zeros(len(index), dtype=np.uint32)
    count = lib.meshopt_simplify(
        out.ctypes.data, index.ctypes.data, len(index), positions.ctypes.data, len(rows), 12,
        0, error, ERROR_ABSOLUTE | PRUNE, None,
    )
    rows, index = _compact(rows, out[:count])
    rows[:, NORMAL] = _smooth_normals(rows, index)
    return rows, index


def sparse(mesh, share):
    """About a share of the triangles, kept or dropped two by two: for cards of leaves."""
    pairs = np.arange(triangle_count(mesh), dtype=np.uint64) // 2
    spread = (pairs * np.uint64(SPREAD)) % np.uint64(1 << 32)
    return pick(mesh, spread < share * (1 << 32))


def thinned(mesh, share):
    """About a share of the triangles, gathered where they crowd: for leaves seen from afar."""
    rows, index = weld(mesh)
    if not len(index):
        return empty()
    positions = np.ascontiguousarray(rows[:, POSITION])
    out = np.zeros(len(index), dtype=np.uint32)
    count = lib.meshopt_simplifySloppy(
        out.ctypes.data, index.ctypes.data, len(index), positions.ctypes.data, len(rows), 12,
        int(len(index) * share) // 3 * 3, 1.0, None,
    )
    return _compact(rows, out[:count])


def ordered(mesh):
    """The same mesh with triangles and vertices in the order they are used: it packs smaller."""
    rows, index = mesh
    if not len(index):
        return empty()
    out = np.zeros(len(index), dtype=np.uint32)
    lib.meshopt_optimizeVertexCache(out.ctypes.data, index.ctypes.data, len(index), len(rows))
    return _compact(rows, out)


def _compact(rows, index):
    if not len(index):
        return empty()
    index = np.ascontiguousarray(index, dtype=np.uint32)
    remap = np.zeros(len(rows), dtype=np.uint32)
    count = lib.meshopt_optimizeVertexFetchRemap(
        remap.ctypes.data, index.ctypes.data, len(index), len(rows)
    )
    return _remapped(rows, index, remap, count)


def _remapped(rows, index, remap, count):
    """The mesh with each vertex moved to where remap sends it, count vertices in all."""
    rows = np.ascontiguousarray(rows)
    kept = np.zeros((count, ROW_WIDTH), dtype=np.float32)
    lib.meshopt_remapVertexBuffer(
        kept.ctypes.data, rows.ctypes.data, len(rows), ROW_BYTES, remap.ctypes.data
    )
    out = np.zeros(len(index), dtype=np.uint32)
    lib.meshopt_remapIndexBuffer(out.ctypes.data, index.ctypes.data, len(index), remap.ctypes.data)
    return kept, out


def _without_slivers(index):
    a, b, c = index.reshape(-1, 3).T
    whole = (a != b) & (b != c) & (a != c)
    return np.ascontiguousarray(index.reshape(-1, 3)[whole].reshape(-1))


def _smooth_normals(rows, index):
    corners = rows[:, POSITION][index.reshape(-1, 3)]
    faces = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    normals = np.zeros((len(rows), 3), dtype=np.float64)
    for corner in range(3):
        np.add.at(normals, index[corner::3], faces)
    lengths = np.linalg.norm(normals, axis=1, keepdims=True)
    flat = lengths[:, 0] < 1e-12
    normals[flat] = rows[flat][:, NORMAL]
    lengths[flat] = np.maximum(np.linalg.norm(normals[flat], axis=1, keepdims=True), 1e-12)
    return (normals / lengths).astype(np.float32)
