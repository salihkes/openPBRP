# A plain tint for the planet's water surfaces where the water module is not running.
extends RefCounted


static func tint(surface: MeshInstance3D) -> void:
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.1, 0.3, 0.45, 0.72)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.2
	surface.material_override = water
