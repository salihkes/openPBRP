// Two original, independently drawn sides. The left panel faces local -Z.
shader_type spatial;
render_mode cull_disabled;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
#else
// Read as stored, as the web filters it; the shader decodes what it reads.
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
#endif
#include "res://src/sky/display.gdshaderinc"
#ifdef PLANET_LAMPS_ON
#define LAMPS_LAMBERT
#include "res://src/planet/lamps.gdshaderinc"
#endif
#define WEB_FRAME_LIGHT
#define WEB_FRAME_LAMBERT
#include "res://src/sky/web_frame.gdshaderinc"

void fragment() {
	// The face seen from behind has its horizontal axis reversed in object space.
	float u = FRONT_FACING ? UV.x * 0.5 : 1.0 - UV.x * 0.5;
	vec4 ink = texture(sheet, vec2(u, UV.y));
	ALBEDO = ink.rgb;
	ROUGHNESS = 1.0;
	ALPHA = ink.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Lit as the web lights it: see web_frame.gdshaderinc.
	ALBEDO = display_decode(ALBEDO);
#endif
#ifdef PLANET_LAMPS_ON
	EMISSION = lamps_over(EMISSION, VERTEX, NORMAL, VIEW, INV_VIEW_MATRIX, ALBEDO, SPECULAR,
		ROUGHNESS, METALLIC);
#endif
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	web_f0 = frame_f0(SPECULAR, ALBEDO, METALLIC);
	web_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION += frame_reflection(web_f0, METALLIC, ROUGHNESS, NORMAL, VIEW,
		mat3(INV_VIEW_MATRIX), vec4(0.0));
	RADIANCE = frame_radiance(vec4(0.0));
	// The engine lays its own fog over the surface; what that differs by is added as light.
	vec3 owed;
	web_fog = frame_fog_under_engine(VERTEX, mat3(INV_VIEW_MATRIX), owed);
	EMISSION += owed;
	web_known = frame_known(ALBEDO, EMISSION, METALLIC);
#endif
}

#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
void light() {
	vec3 shining = LIGHT_COLOR;
	bool is_encoded = frame_is_encoded(LIGHT, LIGHT_IS_DIRECTIONAL, mat3(INV_VIEW_MATRIX), web_at,
		shining);
	vec3 diffuse;
	vec3 shine;
	frame_brdf(NORMAL, LIGHT, VIEW, shining * ATTENUATION, web_f0, ROUGHNESS, METALLIC,
		SPECULAR_AMOUNT, diffuse, shine);
	frame_add_light(diffuse * ALBEDO + shine, is_encoded, ALBEDO, web_known, web_fog,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
#endif
