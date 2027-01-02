// A standard material's surface as a shader of ours: web_surface.gd says when one is needed.

// web_surface.gd writes the shader around this: its render modes, and what the material uses.

// Under the Compatibility renderer every statement is the standard material's own: the
// surface is drawn as that material draws it, but for the lamps' light where asked for.
#include "res://src/sky/display.gdshaderinc"
#ifdef SURFACE_LAMPS
#include "res://src/planet/lamps.gdshaderinc"
#endif
#ifndef SURFACE_UNSHADED
#define WEB_FRAME_LIGHT
#endif
#ifdef SURFACE_BLENDED
#define WEB_FRAME_LAID
#endif
#include "res://src/sky/web_frame.gdshaderinc"

// Colours are worked with as the Compatibility renderer has them, display-encoded. Where
// light stays linear none is marked as a colour: the product is decoded once, as there.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define SURFACE_COLOR : source_color
#define SURFACE_COLORS source_color,
#else
#define SURFACE_COLOR
#define SURFACE_COLORS
#endif
uniform vec4 albedo SURFACE_COLOR = vec4(1.0);
uniform sampler2D texture_albedo : SURFACE_COLORS hint_default_white, SURFACE_SAMPLING;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D texture_metallic : hint_default_white, SURFACE_SAMPLING;
uniform vec4 metallic_texture_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform sampler2D texture_roughness : hint_roughness_r, SURFACE_SAMPLING;
uniform vec4 roughness_texture_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float specular : hint_range(0.0, 1.0, 0.01) = 0.5;
uniform float metallic : hint_range(0.0, 1.0, 0.01) = 0.0;
#ifdef SURFACE_NORMAL_MAP
uniform sampler2D texture_normal : hint_roughness_normal, SURFACE_SAMPLING;
uniform float normal_scale : hint_range(-16.0, 16.0) = 1.0;
#endif
#ifdef SURFACE_EMISSION
uniform sampler2D texture_emission : SURFACE_COLORS hint_default_black, SURFACE_SAMPLING;
uniform vec4 emission SURFACE_COLOR = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 1.0;
#endif
#ifdef SURFACE_ALPHA_SCISSOR
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0, 0.001) = 0.5;
#endif
#ifdef SURFACE_ALPHA_HASH
uniform float alpha_hash_scale : hint_range(0.0, 2.0, 0.01) = 1.0;
#endif
#ifdef SURFACE_GROW
uniform float grow = 0.0;
#endif
#ifdef SURFACE_RIM
uniform sampler2D texture_rim : hint_default_white, SURFACE_SAMPLING;
uniform float rim : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float rim_tint : hint_range(0.0, 1.0, 0.01) = 0.5;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
// From fragment() to light(): the light added at grazing angles, and how far albedo tints it.
varying vec2 surface_rim;
#endif
#endif
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
#ifdef SURFACE_GROW
	VERTEX += NORMAL * grow;
#endif
#ifdef SURFACE_BILLBOARD
	// Turned to the main camera, as a standard material turns its billboards.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(MAIN_CAM_INV_VIEW_MATRIX[0],
		MAIN_CAM_INV_VIEW_MATRIX[1], MAIN_CAM_INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
#ifdef SURFACE_BILLBOARD_KEEPS_SCALE
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
#endif
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
#endif
}

void fragment() {
	vec4 albedo_tex = texture(texture_albedo, UV);
#ifdef SURFACE_VERTEX_COLOR
	albedo_tex *= COLOR;
#endif
	ALBEDO = from_display(albedo.rgb * albedo_tex.rgb);
#ifndef SURFACE_UNSHADED
	METALLIC = dot(texture(texture_metallic, UV), metallic_texture_channel) * metallic;
	SPECULAR = specular;
	ROUGHNESS = dot(texture(texture_roughness, UV), roughness_texture_channel) * roughness;
#endif
#ifdef SURFACE_NORMAL_MAP
	NORMAL_MAP = texture(texture_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
#endif
#ifdef SURFACE_EMISSION
	vec3 emission_tex = texture(texture_emission, UV).rgb;
#ifdef SURFACE_EMISSION_MULTIPLIED
	EMISSION = from_display((emission.rgb * emission_tex) * emission_energy);
#else
	EMISSION = from_display((emission.rgb + emission_tex) * emission_energy);
#endif
#endif
#ifdef SURFACE_ALPHA
	ALPHA *= albedo.a * albedo_tex.a;
#endif
#ifdef SURFACE_RIM
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec2 rim_tex = texture(texture_rim, UV).xy;
	RIM = rim * rim_tex.x;
	RIM_TINT = rim_tint * rim_tex.y;
#else
	surface_rim = vec2(rim, rim_tint) * texture(texture_rim, UV).xy;
#endif
#endif
#ifdef SURFACE_ALPHA_SCISSOR
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
#endif
#ifdef SURFACE_ALPHA_HASH
	ALPHA_HASH_SCALE = alpha_hash_scale;
#endif
#ifndef SURFACE_UNSHADED
	vec3 facing = NORMAL;
#ifdef SURFACE_NORMAL_MAP
	// The engine bends the normal by the map once this function is over; lamps light the
	// bent one, and the sky is mirrored in it.
	vec2 bend = NORMAL_MAP.xy * 2.0 - 1.0;
	facing = normalize(mix(NORMAL, TANGENT * bend.x + BINORMAL * bend.y
		+ NORMAL * sqrt(max(0.0, 1.0 - dot(bend, bend))), NORMAL_MAP_DEPTH));
#endif
#ifdef SURFACE_LAMPS
	EMISSION = lamps_over(EMISSION, VERTEX, facing, VIEW, INV_VIEW_MATRIX, ALBEDO, SPECULAR,
		ROUGHNESS, METALLIC);
#endif
#endif
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	vec3 owed = vec3(0.0);
#ifdef SURFACE_NO_FOG
	vec4 fog = vec4(0.0);
#else
	// The engine lays its own fog over the surface: fog is that for an opaque one, which adds
	// what the web's differs by, and the web's for one among the blended passes.
#ifdef SURFACE_BLENDED
	vec4 fog = frame_fog(VERTEX, mat3(INV_VIEW_MATRIX));
#else
	vec4 fog = frame_fog_under_engine(VERTEX, mat3(INV_VIEW_MATRIX), owed);
#endif
#endif
#ifdef SURFACE_UNSHADED
#ifdef SURFACE_BLENDED
	if (frame_is_known(frame_value(FRAME_HEAD))) {
		ALBEDO = frame_under_fog(frame_show(mix(ALBEDO, fog.rgb, fog.a)), VERTEX,
			mat3(INV_VIEW_MATRIX), fog.a);
	}
#else
	ALBEDO += owed;
#endif
#else
	web_f0 = frame_f0(SPECULAR, ALBEDO, METALLIC);
	web_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION += owed + frame_reflection(web_f0, METALLIC, ROUGHNESS, facing, VIEW,
		mat3(INV_VIEW_MATRIX), vec4(0.0));
	RADIANCE = frame_radiance(vec4(0.0));
	web_fog = fog;
#ifdef SURFACE_BLENDED
	web_albedo = ALBEDO * (1.0 - METALLIC);
	web_laid = frame_laid(frame_known(ALBEDO, EMISSION, METALLIC), fog);
	if (frame_is_known(frame_value(FRAME_HEAD))) {
		// The surface writes what the web's frame holds: the engine adds its fog and no more.
		EMISSION = frame_under_fog(web_laid, VERTEX, mat3(INV_VIEW_MATRIX), fog.a);
		ALBEDO = vec3(0.0);
	}
#else
	web_known = frame_known(ALBEDO, EMISSION, METALLIC);
#endif
#endif
#endif
}

#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
#ifndef SURFACE_UNSHADED
void light() {
	vec3 shining = LIGHT_COLOR;
	bool is_encoded = frame_is_encoded(LIGHT, LIGHT_IS_DIRECTIONAL, mat3(INV_VIEW_MATRIX), web_at,
		shining);
	vec3 diffuse;
	vec3 shine;
	frame_brdf(NORMAL, LIGHT, VIEW, shining * ATTENUATION, web_f0, ROUGHNESS, METALLIC,
		SPECULAR_AMOUNT, diffuse, shine);
#ifdef SURFACE_BLENDED
	vec3 tint = web_albedo;
#else
	vec3 tint = ALBEDO * (1.0 - METALLIC);
#endif
#ifdef SURFACE_RIM
	if (METALLIC < 1.0) {
		// The web adds this with each light, unshadowed for the sun and the moon.
		float grazing = pow(max(1e-4, 1.0 - max(dot(NORMAL, VIEW), 1e-4)),
			max(0.0, (1.0 - ROUGHNESS) * 16.0));
		vec3 whole = tint / max(1.0 - METALLIC, 1e-4);
		diffuse += grazing * surface_rim.x * mix(vec3(1.0), whole, surface_rim.y)
			* (LIGHT_IS_DIRECTIONAL ? shining : shining * ATTENUATION);
	}
#endif
#ifdef SURFACE_BLENDED
	frame_lay_light(diffuse * tint + shine, is_encoded, web_fog, web_laid, DIFFUSE_LIGHT,
		SPECULAR_LIGHT);
#else
	frame_add_light(diffuse * tint + shine, is_encoded, tint, web_known, web_fog, DIFFUSE_LIGHT,
		SPECULAR_LIGHT);
#endif
}
#endif
#endif
