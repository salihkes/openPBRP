# Gives placed things materials of ours in place of standard ones, where those are not enough.
extends RefCounted

# A linear renderer lights ours as the web lights standard ones; and where a server asks for
# every lamp, ours are lit by the lamps' texture under every renderer.
const WebFrame := preload("res://src/sky/web_frame.gd")
const Lamps := preload("res://src/planet/lamps.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const BODY := "#include \"res://src/sky/web_surface.gdshaderinc\"\n"
const FILTERS := {
	BaseMaterial3D.TEXTURE_FILTER_NEAREST: "filter_nearest",
	BaseMaterial3D.TEXTURE_FILTER_LINEAR: "filter_linear",
	BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS: "filter_nearest_mipmap",
	BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS: "filter_linear_mipmap",
	BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC:
		"filter_nearest_mipmap_anisotropic",
	BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC:
		"filter_linear_mipmap_anisotropic",
}
const DEPTH_DRAWS := {
	BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY: "depth_draw_opaque",
	BaseMaterial3D.DEPTH_DRAW_ALWAYS: "depth_draw_always",
	BaseMaterial3D.DEPTH_DRAW_DISABLED: "depth_draw_never",
}
const CULLS := {
	BaseMaterial3D.CULL_BACK: "cull_back",
	BaseMaterial3D.CULL_FRONT: "cull_front",
	BaseMaterial3D.CULL_DISABLED: "cull_disabled",
}
const CHANNELS := [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0),
	Vector4(0, 0, 0, 1), Vector4(0.333333, 0.333333, 0.333333, 0)]
# What a standard material may use besides what is carried over; any of these keeps it as it is.
const UNCARRIED_FEATURES := [
	BaseMaterial3D.FEATURE_CLEARCOAT,
	BaseMaterial3D.FEATURE_ANISOTROPY, BaseMaterial3D.FEATURE_AMBIENT_OCCLUSION,
	BaseMaterial3D.FEATURE_HEIGHT_MAPPING, BaseMaterial3D.FEATURE_SUBSURFACE_SCATTERING,
	BaseMaterial3D.FEATURE_SUBSURFACE_TRANSMITTANCE, BaseMaterial3D.FEATURE_BACKLIGHT,
	BaseMaterial3D.FEATURE_REFRACTION, BaseMaterial3D.FEATURE_DETAIL,
	BaseMaterial3D.FEATURE_BENT_NORMAL_MAPPING,
]
const UNCARRIED_FLAGS := [
	BaseMaterial3D.FLAG_USE_POINT_SIZE,
	BaseMaterial3D.FLAG_FIXED_SIZE,
	BaseMaterial3D.FLAG_UV1_USE_TRIPLANAR, BaseMaterial3D.FLAG_UV2_USE_TRIPLANAR,
	BaseMaterial3D.FLAG_EMISSION_ON_UV2, BaseMaterial3D.FLAG_ALBEDO_TEXTURE_FORCE_SRGB,
	BaseMaterial3D.FLAG_DONT_RECEIVE_SHADOWS, BaseMaterial3D.FLAG_DISABLE_AMBIENT_LIGHT,
	BaseMaterial3D.FLAG_USE_SHADOW_TO_OPACITY, BaseMaterial3D.FLAG_ALBEDO_TEXTURE_MSDF,
	BaseMaterial3D.FLAG_PARTICLE_TRAILS_MODE, BaseMaterial3D.FLAG_DISABLE_SPECULAR_OCCLUSION,
]

# How far ahead of the camera, and how large, the speck is that a shader is first drawn on,
# and for how many frames.
const SPECK_AHEAD := 1.0
const SPECK := 0.002
const SPECK_FRAMES := 3

# A material as given -> the one shown in its place; code -> its shader.
static var _shown := {}
static var _shaders := {}
# The shaders noted by warm(), and those among them drawn once.
static var _wanted := PackedStringArray()
static var _drawn := {}


# Gives every mesh under a node, and the node itself, the materials shown in their place.
static func dress(root: Node) -> void:
	if not is_needed():
		return
	var drawn := root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		drawn.append(root)
	for instance: GeometryInstance3D in drawn:
		if instance.material_override != null:
			instance.material_override = of(instance.material_override)
		if instance is MeshInstance3D and instance.mesh != null:
			_dress_surfaces(instance)
		elif instance is MultiMeshInstance3D and instance.multimesh != null:
			_dress_mesh(instance.multimesh.mesh)


# A mesh instance shows another material in a surface's place without its mesh being changed.
static func _dress_surfaces(instance: MeshInstance3D) -> void:
	for surface in instance.mesh.get_surface_count():
		var given := instance.get_surface_override_material(surface)
		if given == null:
			given = instance.mesh.surface_get_material(surface)
		var shown := of(given)
		if shown != given:
			instance.set_surface_override_material(surface, shown)


# Many copies of one mesh show that mesh's own materials, so the mesh itself is given them.
static func _dress_mesh(mesh: Mesh) -> void:
	if mesh == null:
		return
	for surface in mesh.get_surface_count():
		var given := mesh.surface_get_material(surface)
		var shown := of(given)
		if shown != given:
			mesh.surface_set_material(surface, shown)


# Whether standard materials are shown by ones of ours here.
static func is_needed() -> bool:
	return WebFrame.is_needed() or Lamps.is_on()


# Notes every shader the standard materials kept in a folder will be shown with, for warmed()
# to have the renderer make its programs.
static func warm(folder: String) -> void:
	if not is_needed() or not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		var code := _code_of_file(folder.path_join(file))
		if code != "" and not _wanted.has(code):
			_wanted.append(code)
		await Budget.rest_if_spent()


# The shaders noted so far.
static func noted() -> PackedStringArray:
	return _wanted


# Awaited by whoever keeps a loading screen up: every shader noted is drawn once before the
# camera, one in a frame, so that no frame shown has its programs to make. Returns how many.
static func warmed(host: Node) -> int:
	var camera := host.get_viewport().get_camera_3d() if host.is_inside_tree() else null
	if not is_needed() or camera == null:
		return 0
	var specks: Array[MeshInstance3D] = []
	for code in _wanted:
		if _drawn.has(code) or not is_instance_valid(camera):
			continue
		_drawn[code] = true
		specks.append(_speck(code))
		camera.add_child(specks[-1])
		await host.get_tree().process_frame
	for i in SPECK_FRAMES if not specks.is_empty() else 0:
		await host.get_tree().process_frame
	for speck in specks:
		if is_instance_valid(speck):
			speck.queue_free()
	return specks.size()


# The shader's lines for a standard material kept in a file, or "" for any other file.
static func _code_of_file(path: String) -> String:
	var material := _flags_of(path) if path.ends_with(".res") else null
	return _code(material) if material != null and _is_carried(material) else ""


# A standard material read for what it asks of a shader alone: its pictures, which may be in
# packs not yet here, are stood in for while it is read, and it is kept nowhere.
static func _flags_of(path: String) -> BaseMaterial3D:
	var stands_in: Array[Texture2D] = []
	for named in ResourceLoader.get_dependencies(path):
		var picture := named.get_slice("::", 2) if named.contains("::") else named
		if not ResourceLoader.has_cached(picture):
			var stand_in := PlaceholderTexture2D.new()
			stand_in.take_over_path(picture)
			stands_in.append(stand_in)
	var read := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	for stand_in in stands_in:
		stand_in.resource_path = ""
	return read as BaseMaterial3D


# A square too small to see, a metre before the camera, shown with a shader.
static func _speck(code: String) -> MeshInstance3D:
	if not _shaders.has(code):
		_shaders[code] = Shader.new()
		_shaders[code].code = code
	var material := ShaderMaterial.new()
	material.shader = _shaders[code]
	WebFrame.tell(material)
	Lamps.tell(material)
	var square := QuadMesh.new()
	square.size = Vector2(SPECK, SPECK)
	var speck := MeshInstance3D.new()
	speck.mesh = square
	speck.material_override = material
	speck.position = Vector3(0.0, 0.0, -SPECK_AHEAD)
	return speck


# The material shown in a material's place: the material itself where none of ours is needed,
# and for any material that uses what is not carried over.
static func of(material: Material) -> Material:
	var standard := material as BaseMaterial3D
	if standard == null or not is_needed():
		return material
	if not _shown.has(standard):
		_shown[standard] = _mirror(standard) if _is_carried(standard) else standard
	return _shown[standard]


static func _is_carried(given: BaseMaterial3D) -> bool:
	for feature: int in UNCARRIED_FEATURES:
		if given.get_feature(feature):
			return false
	for flag: int in UNCARRIED_FLAGS:
		if given.get_flag(flag):
			return false
	if not WebFrame.is_needed() and not _is_lamp_lit(given):
		return false
	return (given is StandardMaterial3D
		and given.shading_mode != BaseMaterial3D.SHADING_MODE_PER_VERTEX
		and given.diffuse_mode in [BaseMaterial3D.DIFFUSE_BURLEY, BaseMaterial3D.DIFFUSE_LAMBERT]
		and given.specular_mode != BaseMaterial3D.SPECULAR_TOON
		and given.blend_mode == BaseMaterial3D.BLEND_MODE_MIX
		and given.billboard_mode in [
			BaseMaterial3D.BILLBOARD_DISABLED, BaseMaterial3D.BILLBOARD_ENABLED]
		and given.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED
		and given.alpha_antialiasing_mode == BaseMaterial3D.ALPHA_ANTIALIASING_OFF
		and not given.proximity_fade_enabled
		and given.stencil_mode == BaseMaterial3D.STENCIL_MODE_DISABLED)


# Whether the lamps' texture lights a material: where the engine lights as the web does, that
# is all a material of ours is for. One that turns to the viewer is left to the engine.
static func _is_lamp_lit(given: BaseMaterial3D) -> bool:
	return (Lamps.is_on() and given.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL
		and given.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED)


# The shader that shows a standard material as the web does, or null for one not carried over.
static func shader_of(given: BaseMaterial3D) -> Shader:
	if not _is_carried(given):
		return null
	var code := _code(given)
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	return _shaders[code]


static func _mirror(given: BaseMaterial3D) -> ShaderMaterial:
	var shown := ShaderMaterial.new()
	shown.shader = shader_of(given)
	shown.render_priority = given.render_priority
	shown.next_pass = given.next_pass
	var values := _values(given)
	for parameter: String in values:
		shown.set_shader_parameter(parameter, values[parameter])
	WebFrame.tell(shown)
	Lamps.tell(shown)
	return shown


# As of(), for a material that is one thing's own and will change: update() carries a change.
static func fresh(material: Material) -> Material:
	var standard := material as BaseMaterial3D
	if standard == null or not is_needed() or not _is_carried(standard):
		return material
	return _mirror(standard)


static func update(material: BaseMaterial3D, shown: Material) -> void:
	var mirror := shown as ShaderMaterial
	if mirror == null:
		return
	var values := _values(material)
	for parameter: String in values:
		mirror.set_shader_parameter(parameter, values[parameter])


# The shader's own lines: its render modes and what the material uses, then the shared body.
static func _code(given: BaseMaterial3D) -> String:
	var modes := PackedStringArray(["blend_mix", DEPTH_DRAWS[given.depth_draw_mode],
		CULLS[given.cull_mode]])
	var lines := PackedStringArray()
	var repeat := "repeat_enable" if given.texture_repeat else "repeat_disable"
	lines.append("#define SURFACE_SAMPLING %s, %s" % [FILTERS[given.texture_filter], repeat])
	if _is_lamp_lit(given):
		lines.append("#define SURFACE_LAMPS")
	# The engine's own light, where that is what lights the surface, is as the material asks.
	modes.append("diffuse_burley")
	if given.diffuse_mode == BaseMaterial3D.DIFFUSE_LAMBERT:
		modes[-1] = "diffuse_lambert"
		lines.append("#define WEB_FRAME_LAMBERT\n#define LAMPS_LAMBERT")
	modes.append("specular_schlick_ggx")
	if given.specular_mode == BaseMaterial3D.SPECULAR_DISABLED:
		modes[-1] = "specular_disabled"
		lines.append("#define WEB_FRAME_NO_SPECULAR\n#define LAMPS_NO_SPECULAR")
	if given.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		modes.append("unshaded")
		lines.append("#define SURFACE_UNSHADED")
	if given.no_depth_test:
		modes.append("depth_test_disabled")
	if given.disable_fog:
		modes.append("fog_disabled")
		lines.append("#define SURFACE_NO_FOG")
	if given.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
		modes.append("depth_prepass_alpha")
	lines.append_array(_uses(given))
	return "shader_type spatial;\nrender_mode %s;\n%s\n%s" % [
		", ".join(modes), "\n".join(lines), BODY]


static func _uses(given: BaseMaterial3D) -> PackedStringArray:
	var lines := PackedStringArray()
	if given.vertex_color_use_as_albedo:
		lines.append("#define SURFACE_VERTEX_COLOR")
	if given.grow:
		lines.append("#define SURFACE_GROW")
	if given.rim_enabled:
		lines.append("#define SURFACE_RIM")
	if given.billboard_mode == BaseMaterial3D.BILLBOARD_ENABLED:
		lines.append("#define SURFACE_BILLBOARD")
		if given.billboard_keep_scale:
			lines.append("#define SURFACE_BILLBOARD_KEEPS_SCALE")
	if given.normal_enabled:
		lines.append("#define SURFACE_NORMAL_MAP")
	if given.emission_enabled:
		lines.append("#define SURFACE_EMISSION")
		if given.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY:
			lines.append("#define SURFACE_EMISSION_MULTIPLIED")
	if given.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		lines.append("#define SURFACE_ALPHA")
	if _is_among_blended(given):
		lines.append("#define SURFACE_BLENDED")
	if given.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		lines.append("#define SURFACE_ALPHA_SCISSOR")
	if given.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
		lines.append("#define SURFACE_ALPHA_HASH")
	return lines


# Whether the renderer draws a material among the blended passes, where the frame already
# holds what the web's holds: the surface then writes that, not light.
static func _is_among_blended(given: BaseMaterial3D) -> bool:
	return (given.no_depth_test
		or given.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED
		or given.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA,
			BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS])


# The shader's values. Colours go as they are, display-encoded, as the web's shader has them:
# WebFrame.plain() keeps a linear renderer from decoding them on the way.
static func _values(given: BaseMaterial3D) -> Dictionary:
	var values := {
		"albedo": WebFrame.plain(given.albedo_color), "texture_albedo": given.albedo_texture,
		"roughness": given.roughness, "texture_roughness": given.roughness_texture,
		"roughness_texture_channel": CHANNELS[given.roughness_texture_channel],
		"metallic": given.metallic, "texture_metallic": given.metallic_texture,
		"metallic_texture_channel": CHANNELS[given.metallic_texture_channel],
		"specular": given.metallic_specular,
		"uv1_scale": given.uv1_scale, "uv1_offset": given.uv1_offset,
		"alpha_scissor_threshold": given.alpha_scissor_threshold,
		"alpha_hash_scale": given.alpha_hash_scale, "grow": given.grow_amount,
	}
	if given.normal_enabled:
		values["texture_normal"] = given.normal_texture
		values["normal_scale"] = given.normal_scale
	if given.rim_enabled:
		values["texture_rim"] = given.rim_texture
		values["rim"] = given.rim
		values["rim_tint"] = given.rim_tint
	if given.emission_enabled:
		values["texture_emission"] = given.emission_texture
		values["emission"] = WebFrame.plain(given.emission)
		values["emission_energy"] = given.emission_energy_multiplier
	return values

