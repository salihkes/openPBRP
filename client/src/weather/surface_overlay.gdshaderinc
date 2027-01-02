// Snow and rainwater lying on whatever stands on the planet, drawn over any material.

#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/place.gdshaderinc"
#include "res://src/weather/roof_map.gdshaderinc"
// OVERLAY_LITE, defined before this file, leaves out the pools, the sheen and the rings.
#ifndef OVERLAY_LITE
#include "res://src/weather/rain_rings.gdshaderinc"
#endif
#ifdef OVERLAY_LITE
#define WEB_FRAME_LAMBERT
#define WEB_FRAME_NO_SPECULAR
#define LAMPS_LAMBERT
#define LAMPS_NO_SPECULAR
#endif
#ifdef PLANET_LAMPS_ON
#include "res://src/planet/lamps.gdshaderinc"
#endif
#define WEB_FRAME_LIGHT
#define WEB_FRAME_LAID
#include "res://src/sky/web_frame.gdshaderinc"

const vec3 SNOW = vec3(0.82, 0.86, 0.90);
const float FILM_DARKENING = 0.36;
// Metres a wall looks outward for open sky, so outer walls are rained on and inner ones are not.
const float WALL_LOOKOUT = 1.2;

// Snow lying where the viewer stands, 0 to 1.
uniform float snow_cover = 0.0;
// The water film where the viewer stands, 0 to 1.
uniform float wetness = 0.0;
// Rain falling now, 0 to 1.
uniform float rain = 0.0;
// Seconds on the shared clock, wrapped by the controller.
uniform float ring_time = 0.0;
// The depth fog: its share per scene unit and its colour in linear light. The engine would add
// it in full to a surface that is mostly see-through.
uniform float haze = 0.0;
uniform vec3 haze_color = vec3(0.0);

// Where the surface is and how it faces, in the planet's frame.
varying vec3 planet_position;
varying vec3 planet_normal;

float lie_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float lie_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	vec2 k = vec2(0.0, 1.0);
	return mix(
		mix(mix(lie_hash(i), lie_hash(i + k.yxx), u.x),
			mix(lie_hash(i + k.xyx), lie_hash(i + k.yyx), u.x), u.y),
		mix(mix(lie_hash(i + k.xxy), lie_hash(i + k.yxy), u.x),
			mix(lie_hash(i + k.xyy), lie_hash(i + k.yyy), u.x), u.y), u.z);
}

// Where snow and water settle first: an uneven field from 0 to 1 fixed to the planet.
float hollows(vec3 p) {
#ifdef OVERLAY_LITE
	return lie_noise(p * 0.9);
#else
	return lie_noise(p * 0.45) * 0.56 + lie_noise(p * 1.3 + vec3(7.1, 3.4, 5.9)) * 0.30
		+ lie_noise(p * 3.6 + vec3(13.7, 9.2, 2.3)) * 0.14;
#endif
}

// 1 where the map's cell has no roof well above a height, else 0.
float cell_open(ivec2 cell, float height) {
	return 1.0 - smoothstep(0.8, 1.8, roof_height(cell) - height);
}

// 1 under open sky, 0 under a roof, blended between the map's cells.
float open_sky(vec3 p, vec3 normal) {
	vec3 from = p - roof_origin;
	vec3 aside = from + (normal - roof_up * dot(normal, roof_up)) * WALL_LOOKOUT;
	vec2 at = roof_spot(aside);
	if (!is_on_roof_map(at)) { return 1.0; }
	vec2 spot = at * vec2(textureSize(roofs, 0)) - 0.5;
	ivec2 cell = ivec2(floor(spot));
	vec2 share = fract(spot);
	float height = dot(from, roof_up);
	float near_row = mix(cell_open(cell, height), cell_open(cell + ivec2(1, 0), height), share.x);
	float far_row = mix(cell_open(cell + ivec2(0, 1), height),
		cell_open(cell + ivec2(1, 1), height), share.x);
	return smoothstep(0.35, 0.95, mix(near_row, far_row, share.y));
}

void vertex() {
	planet_position = to_planet((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	planet_normal = turn_to_planet(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 up = normalize(planet_position);
	float slope = dot(normalize(planet_normal), up);
	float hollow = hollows(planet_position);
	float open = open_sky(planet_position, normalize(planet_normal));
	float falling = rain * open;

	// Thin snow lies in patches on level tops; deep snow reaches steeper roofs.
	float gather = smoothstep(mix(0.82, 0.30, snow_cover), 0.96, slope);
	float patches = smoothstep(0.58 - snow_cover * 0.50, 0.78 - snow_cover * 0.50, hollow);
	patches = max(patches, smoothstep(0.80, 0.97, snow_cover));
	float snow = min(1.0, snow_cover * 2.5) * patches * gather * open;

	// Tops hold a film; walls take wind-blown rain and drain sooner.
	float water = max(wetness, 0.28 * rain) * open * (1.0 - snow_cover);
	float crown = smoothstep(-0.03, 0.90, slope);
	float runoff = smoothstep(-0.72, -0.08, slope) * (0.17 * wetness + 0.52 * rain) * open;
	float film = max(crown * smoothstep(0.0, 0.91, water), runoff * (1.0 - snow_cover))
		* (1.0 - snow);

	float alpha = snow + film * FILM_DARKENING;
	if (alpha < 0.004) { discard; }
	// The blend adds this colour in full and dims what is beneath by alpha.
	float clear = exp(-length(VERTEX) * haze);
	ALBEDO = to_display(SNOW * snow * clear);
	EMISSION = to_display(haze_color * (1.0 - clear) * alpha);
	ALPHA = alpha;
	METALLIC = 0.0;
#ifdef OVERLAY_LITE
	ROUGHNESS = 1.0;
#else
	// Level hollows fill into pools once the film is deep enough.
	float level = 0.81 - 0.21 * water;
	float pool = smoothstep(level - 0.03, level + 0.03, hollow) * smoothstep(0.19, 0.50, water)
		* smoothstep(0.965, 0.997, slope) * (1.0 - snow);
	ROUGHNESS = mix(mix(0.38, 0.055, pool), 0.86, snow);
	SPECULAR = mix(0.36 * film, 0.35, snow) * clear;
	if (falling > 0.02 && slope > 0.9) {
		NORMAL = rain_ring_normal(planet_position, VERTEX / planet_unit, up, NORMAL,
			max(pool, 0.25 * smoothstep(0.10, 0.80, film)), falling, ring_time);
	}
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
	web_fog = vec4(0.0);
	web_albedo = ALBEDO;
	web_laid = frame_laid(frame_known(ALBEDO, EMISSION, METALLIC), web_fog);
	if (frame_is_known(frame_value(FRAME_HEAD))) {
		// The overlay writes what the web's frame holds, and the engine adds nothing of its own.
		EMISSION = web_laid;
		ALBEDO = vec3(0.0);
	}
#endif
}

#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
// The web adds its shadowed sun after encoding; the renderers that keep light linear add each
// light as the web's frame does.
void light() {
	vec3 shining = LIGHT_COLOR;
	bool is_encoded = frame_is_encoded(LIGHT, LIGHT_IS_DIRECTIONAL, mat3(INV_VIEW_MATRIX), web_at,
		shining);
	vec3 diffuse;
	vec3 shine;
	frame_brdf(NORMAL, LIGHT, VIEW, shining * ATTENUATION, web_f0, ROUGHNESS, METALLIC,
		SPECULAR_AMOUNT, diffuse, shine);
	frame_lay_light(diffuse * web_albedo + shine, is_encoded, web_fog, web_laid, DIFFUSE_LIGHT,
		SPECULAR_LIGHT);
}
#endif
