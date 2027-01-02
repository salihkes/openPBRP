# The planet's own space, metres from its centre, for a planet moved, turned or shrunk in a scene.
extends RefCounted

const FITTED := &"light_fitted"


# Moves a node to where the planet is, so its children are placed in the planet's metres. One
# added beside the planet is there already; any other follows a frame behind a moving planet.
static func keep(node: Node3D, planet: Node3D) -> void:
	if not is_instance_valid(planet) or not planet.is_inside_tree() or not node.is_inside_tree():
		return
	if node.global_transform != planet.global_transform:
		node.global_transform = planet.global_transform


# Scene units to one unit of a node's own space. The engine measures sight ranges and the
# reach of sounds in the scene's units, whatever the nodes above them are scaled by.
static func unit(space: Node3D) -> float:
	return space.global_basis.get_scale().x


# Gives a map piece's lights the reach they have in metres: the engine measures it in the scene's
# units. Once for each light.
static func fit_lights(root: Node, space: Node3D) -> void:
	var scale := unit(space)
	if is_equal_approx(scale, 1.0):
		return
	for node in root.get_children(true):
		fit_lights(node, space)
	if root.has_meta(FITTED):
		return
	if root is OmniLight3D:
		root.omni_range *= scale
		root.light_energy *= pow(scale, root.omni_attenuation)
		root.set_meta(FITTED, true)
	elif root is SpotLight3D:
		root.spot_range *= scale
		root.light_energy *= pow(scale, root.spot_attenuation)
		root.set_meta(FITTED, true)


# A direction of the scene as a node's own space has it, its length kept.
static func direction(space: Node3D, toward: Vector3) -> Vector3:
	return space.global_basis.inverse() * toward * unit(space)
