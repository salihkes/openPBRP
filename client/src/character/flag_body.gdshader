// The countryball's skin: its flag, lit like any matte surface.
shader_type spatial;

#include "res://src/character/flag_art.gdshaderinc"
#include "res://src/sky/display.gdshaderinc"
#ifdef PLANET_LAMPS_ON
#define LAMPS_LAMBERT
#include "res://src/planet/lamps.gdshaderinc"
#endif
#define WEB_FRAME_LIGHT
#define WEB_FRAME_LAMBERT
#include "res://src/sky/web_frame.gdshaderinc"

void fragment() {
	ALBEDO = flag_art(UV).rgb;
	ROUGHNESS = 1.0;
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
