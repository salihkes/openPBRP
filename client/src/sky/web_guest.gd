# Gives another game's own shaders the web's frame where a renderer keeps light linear.
extends RefCounted

# The web's renderer lights a visitor's own shaders as it lights anything. A linear renderer
# would sum their light another way, so there each is given this world's own frame code.
const WebFrame := preload("res://src/sky/web_frame.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const WebLabel := preload("res://src/sky/web_label.gd")
const HEAD := """
#include "res://src/sky/display.gdshaderinc"
#define WEB_FRAME_EVERYWHERE
%s
#include "res://src/sky/web_frame.gdshaderinc"
"""
# What a shader that has the frame already names: this world's own, or one given it before.
const OURS := "res://src/sky/web_"
const LIT := "#define WEB_FRAME_LIGHT"
const LAID := "#define WEB_FRAME_LAID"
const LAMBERT := "#define WEB_FRAME_LAMBERT"
const NO_SPECULAR := "#define WEB_FRAME_NO_SPECULAR"
# What fragment() ends with, by the kind of surface: see web_surface.gdshaderinc.
const FOG := "\tvec4 guest_fog = %s;\n"
const FOGS := {
	"none": "vec4(0.0)",
	"blended": "frame_fog(VERTEX, mat3(INV_VIEW_MATRIX))",
	"opaque": "frame_fog_under_engine(VERTEX, mat3(INV_VIEW_MATRIX), guest_owed)",
}
const UNSHADED_OPAQUE := "\tALBEDO += guest_owed;\n"
const UNSHADED_BLENDED := """	if (frame_is_known(frame_value(FRAME_HEAD))) {
		ALBEDO = frame_under_fog(frame_show(mix(ALBEDO, guest_fog.rgb, guest_fog.a)), VERTEX,
			mat3(INV_VIEW_MATRIX), guest_fog.a);
	}
"""
const UNSHADED_ADDED := "\tALBEDO = frame_show(ALBEDO);\n"
const LIT_START := """	web_f0 = frame_f0(SPECULAR, ALBEDO, METALLIC);
	web_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION += guest_owed + frame_reflection(web_f0, METALLIC, ROUGHNESS, %s, VIEW,
		mat3(INV_VIEW_MATRIX), vec4(0.0));
	RADIANCE = frame_radiance(vec4(0.0));
	web_fog = guest_fog;
"""
const LIT_OPAQUE := "\tweb_known = frame_known(ALBEDO, EMISSION, METALLIC);\n"
const LIT_BLENDED := """	web_albedo = ALBEDO * (1.0 - METALLIC);
	web_laid = frame_laid(frame_known(ALBEDO, EMISSION, METALLIC), guest_fog);
	if (frame_is_known(frame_value(FRAME_HEAD))) {
		EMISSION = frame_under_fog(web_laid, VERTEX, mat3(INV_VIEW_MATRIX), guest_fog.a);
		ALBEDO = vec3(0.0);
	}
"""
# The normal the engine bends by a normal map once fragment() is over.
const BENT := """	vec2 guest_bend = NORMAL_MAP.xy * 2.0 - 1.0;
	vec3 guest_facing = normalize(mix(NORMAL, TANGENT * guest_bend.x + BINORMAL * guest_bend.y
		+ NORMAL * sqrt(max(0.0, 1.0 - dot(guest_bend, guest_bend))), NORMAL_MAP_DEPTH));
"""
const LIGHT := """
void light() {
	vec3 guest_shining = LIGHT_COLOR;
	bool guest_encoded = frame_is_encoded(LIGHT, LIGHT_IS_DIRECTIONAL, mat3(INV_VIEW_MATRIX),
		web_at, guest_shining);
	vec3 guest_diffuse;
	vec3 guest_specular;
	frame_brdf(NORMAL, LIGHT, VIEW, guest_shining * ATTENUATION, web_f0, ROUGHNESS, METALLIC,
		SPECULAR_AMOUNT, guest_diffuse, guest_specular);
%s}
"""
const LIGHT_OPAQUE := """	vec3 guest_tint = ALBEDO * (1.0 - METALLIC);
	frame_add_light(guest_diffuse * guest_tint + guest_specular, guest_encoded, guest_tint,
		web_known, web_fog, DIFFUSE_LIGHT, SPECULAR_LIGHT);
"""
const LIGHT_BLENDED := """	vec3 guest_gain = guest_diffuse * web_albedo + guest_specular;
	frame_lay_light(guest_gain, guest_encoded, web_fog, web_laid, DIFFUSE_LIGHT, SPECULAR_LIGHT);
"""
# Around a shader's own light(): what that adds for one light is summed as the web's frame does.
const OWN_LIGHT := """void light() {
	vec3 guest_shining = LIGHT_COLOR;
	bool guest_encoded = frame_is_encoded(LIGHT, LIGHT_IS_DIRECTIONAL, mat3(INV_VIEW_MATRIX),
		web_at, guest_shining);
	vec3 guest_diffuse = vec3(0.0);
	vec3 guest_specular = vec3(0.0);
	{%s}
%s}"""
const OWN_WORDS := {"DIFFUSE_LIGHT": "guest_diffuse", "SPECULAR_LIGHT": "guest_specular",
	"LIGHT_COLOR": "guest_shining"}

# A shader given the frame -> its own code, to give back.
static var _own_code := {}
# The viewports whose lamps' shadows were given finer depths, to give back.
static var _deepened: Array[Viewport] = []


# Gives everything drawn under a node the web's frame: its standard materials as this world's
# own are given it, its shaders around their own code. The web itself only deepens its shadows.
static func dress(root: Node) -> void:
	if not WebFrame.is_needed():
		_deepen_shadows(root)
		return
	WebSurface.dress(root)
	var drawn := root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		drawn.append(root)
	for instance: GeometryInstance3D in drawn:
		if instance is Label3D:
			WebLabel.dress(instance)
		for material in _materials(instance):
			_dress_material(material)


# Another game's lights are set for a renderer that holds a shadow off the more the farther it
# falls. The web's holds it off less, so keeps the depths of lamps' shadows finer instead.
static func _deepen_shadows(root: Node) -> void:
	var viewport := root.get_viewport() if root.is_inside_tree() else null
	if viewport != null and viewport.positional_shadow_atlas_16_bits:
		viewport.positional_shadow_atlas_16_bits = false
		_deepened.append(viewport)


# Gives every shader its own code back: the world whose frame they were given is left.
static func restore() -> void:
	for viewport in _deepened:
		if is_instance_valid(viewport):
			viewport.positional_shadow_atlas_16_bits = true
	_deepened.clear()
	for shader: Shader in _own_code:
		shader.code = _own_code[shader]
	_own_code.clear()


# A shader is given the frame where it is kept, so that whatever its own game draws with it,
# now or later, is drawn with the frame.
static func _dress_material(material: Material) -> void:
	var seen := {}
	while material != null and not seen.has(material):
		seen[material] = true
		var own := material as ShaderMaterial
		if own != null and own.shader != null and not _own_code.has(own.shader):
			_give_frame(own.shader)
		material = material.next_pass


static func _give_frame(shader: Shader) -> void:
	var code := adapted(shader)
	if code != "":
		WebFrame.tell_everywhere()
		_own_code[shader] = shader.code
		shader.code = code


static func _materials(instance: GeometryInstance3D) -> Array[Material]:
	var found: Array[Material] = [instance.material_override, instance.material_overlay]
	var mesh: Mesh = null
	if instance is MeshInstance3D:
		mesh = (instance as MeshInstance3D).mesh
	elif instance is MultiMeshInstance3D and (instance as MultiMeshInstance3D).multimesh != null:
		mesh = (instance as MultiMeshInstance3D).multimesh.mesh
	for surface in mesh.get_surface_count() if mesh != null else 0:
		found.append(mesh.surface_get_material(surface))
		if instance is MeshInstance3D:
			found.append((instance as MeshInstance3D).get_surface_override_material(surface))
	return found


# The shader's own code with the frame's around it, or "": one that is not a surface's, or
# whose own lines cannot be found.
static func adapted(shader: Shader) -> String:
	var code := _with_whole_paths(shader.code, shader.resource_path.get_base_dir())
	var bare := _without_comments(code)
	var modes := _modes(bare)
	var head_at := _end_of_head(bare)
	if head_at < 0 or bare.contains(OURS):
		return ""
	if modes.has("blend_mul") or modes.has("blend_sub"):
		return ""
	var plan := _plan(bare, modes)
	# Each change: where it starts, where it ends, what stands there. Made last to first.
	var changes := [[head_at, head_at, plan.head]]
	var body_end := _end_of_function(bare, "fragment")
	if body_end < 0:
		code += "\nvoid fragment() {\n" + plan.tail + "}\n"
	else:
		changes.append([body_end, body_end, plan.tail])
	var own := _span_of_function(bare, "light")
	if plan.light == "":
		pass
	elif own.is_empty():
		code += plan.light
	else:
		var body := code.substr(own[1], own[2] - own[1])
		for word: String in OWN_WORDS:
			body = RegEx.create_from_string("\\b%s\\b" % word).sub(body, OWN_WORDS[word], true)
		changes.append([own[0], own[2] + 1, OWN_LIGHT % [body, plan.own]])
	changes.sort_custom(func(one: Array, other: Array) -> bool: return one[0] > other[0])
	for change: Array in changes:
		code = code.substr(0, change[0]) + change[2] + code.substr(change[1])
	return code


# What is put around a shader's code, by how it is drawn: {head, tail, light}.
static func _plan(bare: String, modes: PackedStringArray) -> Dictionary:
	var is_lit := not modes.has("unshaded")
	var is_added := modes.has("blend_add")
	var is_blended := (is_added or modes.has("depth_draw_never") or modes.has("depth_test_disabled")
		or modes.has("depth_prepass_alpha") or modes.has("blend_premul_alpha")
		or (_writes(bare, "ALPHA") and not _writes(bare, "ALPHA_SCISSOR_THRESHOLD")))
	var defines := PackedStringArray()
	if is_lit:
		defines.append(LIT)
		if is_blended:
			defines.append(LAID)
		if not modes.has("diffuse_burley"):
			defines.append(LAMBERT)
		if modes.has("specular_disabled"):
			defines.append(NO_SPECULAR)
	var fog: String = FOGS["none" if modes.has("fog_disabled") else (
		"blended" if is_blended else "opaque")]
	var tail := "\tvec3 guest_owed = vec3(0.0);\n" + FOG % fog
	if is_lit:
		var bends := _writes(bare, "NORMAL_MAP")
		tail += (BENT if bends else "") + LIT_START % ("guest_facing" if bends else "NORMAL")
		tail += LIT_BLENDED if is_blended else LIT_OPAQUE
	elif is_added:
		tail += UNSHADED_ADDED
	else:
		tail += UNSHADED_BLENDED if is_blended else UNSHADED_OPAQUE
	return {"head": HEAD % "\n".join(defines), "tail": tail,
		"light": LIGHT % (LIGHT_BLENDED if is_blended else LIGHT_OPAQUE) if is_lit else "",
		"own": LIGHT_BLENDED if is_blended else LIGHT_OPAQUE}


# Includes named beside the shader's own file are named in full: the copy has no file.
static func _with_whole_paths(code: String, folder: String) -> String:
	if folder == "":
		return code
	var found := RegEx.create_from_string("#include\\s+\"(?!res://)([^\"]+)\"")
	return found.sub(code, "#include \"%s/$1\"" % folder, true)


# The code with every comment blanked, each character where it was. What stands between quotes
# is no comment, whatever it looks like: the path of an include.
static func _without_comments(code: String) -> String:
	var found := RegEx.create_from_string("\"[^\"\\n]*\"|//[^\\n]*|/\\*[\\s\\S]*?\\*/")
	var bare := code
	for part in found.search_all(code):
		if not part.get_string().begins_with("\""):
			var blank := " ".repeat(part.get_end() - part.get_start())
			bare = bare.substr(0, part.get_start()) + blank + bare.substr(part.get_end())
	return bare


static func _modes(bare: String) -> PackedStringArray:
	var modes := PackedStringArray()
	var found := RegEx.create_from_string("render_mode\\s+([^;]+);")
	for line in found.search_all(bare):
		for mode in line.get_string(1).split(","):
			modes.append(mode.strip_edges())
	return modes


# Just past the shader's type and render modes, where its own lines begin.
static func _end_of_head(bare: String) -> int:
	var found := RegEx.create_from_string("shader_type\\s+spatial\\s*;(\\s*render_mode\\s+[^;]+;)*")
	var head := found.search(bare)
	return head.get_end() if head != null else -1


static func _writes(bare: String, what: String) -> bool:
	return RegEx.create_from_string("\\b%s\\s*[-+*/]?=[^=]" % what).search(bare) != null


# Where a function's last brace stands, or -1.
static func _end_of_function(bare: String, name: String) -> int:
	var span := _span_of_function(bare, name)
	return -1 if span.is_empty() else span[2]


# Where a function begins, where its lines begin and where its last brace stands; or nothing.
static func _span_of_function(bare: String, name: String) -> PackedInt32Array:
	var found := RegEx.create_from_string("void\\s+%s\\s*\\(\\s*\\)\\s*\\{" % name).search(bare)
	if found == null:
		return PackedInt32Array()
	var depth := 1
	var at := found.get_end()
	while at < bare.length() and depth > 0:
		depth += int(bare[at] == "{") - int(bare[at] == "}")
		at += 1
	if depth != 0:
		return PackedInt32Array()
	return PackedInt32Array([found.get_start(), found.get_end(), at - 1])
