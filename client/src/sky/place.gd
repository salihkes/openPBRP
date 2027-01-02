# Where a planet sits in a scene. The planet's frame is metres from its centre, +Y its north pole.
extends RefCounted

const TO_WORLD := &"world_from_planet"
const TO_PLANET := &"planet_from_world"
const UNIT := &"planet_unit"


# The transform from the planet's frame to the scene's, read from a node that sits in the frame.
static func frame(node: Node3D) -> Transform3D:
	return node.global_transform if node.is_inside_tree() else Transform3D.IDENTITY


# Scene units to one metre of the planet.
static func unit(placed: Transform3D) -> float:
	return placed.basis.x.length()


# The rotation alone, for taking a direction of the planet's frame into the scene's.
static func turn(placed: Transform3D) -> Basis:
	return placed.basis.orthonormalized()


# Gives a material whose shader includes place.gdshaderinc the planet's frame.
static func tell(material: ShaderMaterial, placed: Transform3D) -> void:
	material.set_shader_parameter(TO_WORLD, placed)
	material.set_shader_parameter(TO_PLANET, placed.affine_inverse())
	material.set_shader_parameter(UNIT, unit(placed))
