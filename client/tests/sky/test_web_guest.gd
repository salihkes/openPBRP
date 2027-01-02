# Checks the frame's code is put around another game's shader where it belongs.
extends SceneTree

const WebGuest := preload("res://src/sky/web_guest.gd")
const Checks := preload("res://tests/support/checks.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const EXPECTED_CHECKS := 14
const LIT := """// A lit surface; its include is named beside it.
shader_type spatial;
render_mode diffuse_burley;
#include "beside.gdshaderinc"
uniform vec3 tint = vec3(1.0);
void fragment() {
	if (UV.x > 2.0) { discard; }
	ALBEDO = tint;
}
"""
const OWN_LIGHT := """shader_type spatial;
render_mode cull_disabled, specular_disabled;
void fragment() {
	ALBEDO = vec3(0.5);
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION;
}
"""
const ADDED := """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, fog_disabled;
void fragment() {
	ALBEDO = vec3(1.0, 0.5, 0.2);
}
"""
const GLASS := """shader_type spatial;
render_mode cull_disabled,depth_draw_never;
void fragment(){
	ALBEDO = vec3(.013,.061,.089);
	ALPHA = .5;
}
"""
const OURS := """shader_type spatial;
#include "res://src/sky/web_surface.gdshaderinc"
"""

var _check := Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var lit := _adapted(LIT, "res://shaders/lit.gdshader")
	_check.ok(lit.contains("#include \"res://shaders/beside.gdshaderinc\""),
		"an include named beside the shader is named in full")
	_check.ok(lit.find("render_mode diffuse_burley;") < lit.find("web_frame.gdshaderinc")
		and lit.find("web_frame.gdshaderinc") < lit.find("uniform vec3 tint"),
		"the frame's code comes after the render modes and before the shader's own lines")
	_check.ok(not lit.contains("WEB_FRAME_LAMBERT") and lit.contains("#define WEB_FRAME_LIGHT"),
		"a Burley surface is lit as one")
	_check.ok(lit.find("ALBEDO = tint;") < lit.find("web_known = frame_known")
		and lit.find("web_known = frame_known") < lit.find("void light()"),
		"what the frame needs is worked out at the end of fragment(), and a light() follows")
	var own := _adapted(OWN_LIGHT, "")
	_check.ok(own.contains("guest_diffuse += guest_shining * ATTENUATION;")
		and own.count("void light()") == 1 and own.contains("WEB_FRAME_NO_SPECULAR"),
		"a shader's own light() is kept, what it adds summed as the frame sums light")
	_check.ok(own.contains("frame_add_light(guest_diffuse * guest_tint + guest_specular"),
		"and that sum is the opaque one")
	var added := _adapted(ADDED, "")
	_check.ok(added.contains("ALBEDO = frame_show(ALBEDO);") and not added.contains("void light()")
		and added.contains("guest_fog = vec4(0.0)"), "light added to the picture is shown as it is")
	var glass := _adapted(GLASS, "")
	_check.ok(glass.contains("#define WEB_FRAME_LAID") and glass.contains("frame_lay_light(")
		and glass.contains("WEB_FRAME_LAMBERT"), "a see-through lit surface is laid over the frame")
	_check.ok(_adapted(OURS, "") == "", "a shader that has the frame already is left alone")
	_check.ok(_adapted("shader_type canvas_item;\n", "") == "",
		"and so is one that is no surface's")
	var there := "res://there/beside.gdshaderinc"
	var quoted := _adapted(LIT.replace("beside.gdshaderinc", there), "")
	_check.ok(quoted.contains("#include \"res://there/beside.gdshaderinc\"")
		and quoted.contains("web_known = frame_known"),
		"a path between quotes is no comment, whatever its slashes look like")
	var braces := _adapted(LIT, "")
	_check.ok(braces.find("discard; }") < braces.find("web_known")
		and braces.count("{") == braces.count("}"),
		"fragment()'s last brace is found past the braces within")
	_check_shadows()
	_check.finish(self, "web guest", EXPECTED_CHECKS)


# Under the web's renderer a guest's lights have their shadows' depths kept finer.
func _check_shadows() -> void:
	var guest := Node3D.new()
	root.add_child(guest)
	WebGuest.dress(guest)
	_check.ok(root.positional_shadow_atlas_16_bits == WebFrame.is_needed(),
		"where a guest is drawn by the web's renderer, lamps' shadows are kept at finer depths")
	WebGuest.restore()
	_check.ok(root.positional_shadow_atlas_16_bits, "and as they were once the world is left")
	guest.free()


func _adapted(code: String, path: String) -> String:
	var shader := Shader.new()
	shader.code = code
	if path != "":
		shader.take_over_path(path)
	return WebGuest.adapted(shader)
