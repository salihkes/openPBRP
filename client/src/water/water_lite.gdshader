// Water for low quality and headsets: the same waves, with plain transparency for refraction.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

#include "res://src/water/waves.gdshaderinc"
#include "res://src/sky/display.gdshaderinc"
#ifdef PLANET_LAMPS_ON
// A lamp's light off the water, as light() below has it for the web. sun_glitter() for a light
// that is not the sun is written out here: called from this loop it cost every pixel dearly.
vec3 water_lamp_shine(vec3 n, vec3 l, vec3 v, vec3 light, vec3 albedo, vec3 f0, float roughness,
		float metallic, float specular_amount) {
	float nl = max(dot(n, l), 0.0);
	if (nl <= 0.0) {
		return vec3(0.0);
	}
	vec3 half_vec = normalize(l + v);
	float nh = clamp(dot(n, half_vec), 0.0, 1.0);
	float vh = clamp(dot(v, half_vec), 0.0, 1.0);
	float nv = max(dot(n, v), 0.035);
	float width = max(0.43, 0.20 + 0.65 * roughness);
	float a2 = width * width * width * width;
	float denom = 1.0 + (a2 - 1.0) * nh * nh;
	float distribution = a2 / (PI * denom * denom);
	float k = 0.5 * width * width;
	float visibility = 0.25 / ((nv * (1.0 - k) + k) * (nl * (1.0 - k) + k));
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - vh, 5.0);
	vec3 reflected = light * (nl * distribution * visibility * fresnel);
	float peak = max(reflected.r, max(reflected.g, reflected.b));
	return light * (nl / PI) * albedo * (1.0 - metallic) + reflected / (1.0 + peak / 0.82);
}
#define LAMP_SHINE water_lamp_shine
#include "res://src/planet/lamps.gdshaderinc"
#endif
#define WEB_FRAME_LIGHT
#define WEB_FRAME_LAID
#include "res://src/sky/web_frame.gdshaderinc"

const vec3 BODY = vec3(0.020, 0.095, 0.125);

void fragment() {
	// The surface in the planet's frame, and in view space measured in metres.
	vec3 p = to_planet((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec3 at = VERTEX / planet_unit;
	vec3 radial = normalize(p);
	vec3 n = normalize(turn_to_planet(mat3(INV_VIEW_MATRIX) * NORMAL));
	if (abs(dot(n, radial)) > 0.985) {
		n = radial;
		if (!FRONT_FACING && length(to_planet(INV_VIEW_MATRIX[3].xyz)) > length(p) + 0.7) {
			discard;
		}
		NORMAL = mat3(VIEW_MATRIX) * turn_to_world(n);
	}
	float footprint = max(length(dFdx(at)), length(dFdy(at)));
	vec3 swell;
	float wind_force;
	vec3 slope_view = mat3(VIEW_MATRIX)
		* turn_to_world(sheet_slope(p, n, footprint, swell, wind_force));
	if (dot(NORMAL, VIEW) < 0.0) { NORMAL = -NORMAL; }
	if (!FRONT_FACING) { slope_view = -slope_view; }
	NORMAL = normalize(NORMAL - slope_view);
	float incident = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - incident, 5.0);
	// On the depth-free path the bed itself supplies the shallow-water variation.
	vec3 body = mix(BODY, vec3(0.006, 0.133, 0.236), currents.x);
	body = mix(body, vec3(0.062, 0.169, 0.230), currents.y);
	body = body * (1.0 - currents.z - currents.w) + currents.z * vec3(0.013, 0.118, 0.146)
		+ currents.w * vec3(0.009, 0.157, 0.213);
	ALBEDO = to_display(body * (1.0 - fresnel));
	METALLIC = 0.0;
	ROUGHNESS = 0.19 + 0.10 * wind_force + 0.080 * rain;
	SPECULAR = 0.31;
	// Looking straight down the bed shows through; at a glancing angle the surface is a mirror.
	ALPHA = FRONT_FACING ? mix(0.62, 0.97, smoothstep(0.02, 0.5, fresnel)) : 0.55;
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
	web_fog = frame_fog(VERTEX, mat3(INV_VIEW_MATRIX));
	web_albedo = ALBEDO;
	web_laid = frame_laid(frame_known(ALBEDO, EMISSION, METALLIC), web_fog);
	if (frame_is_known(frame_value(FRAME_HEAD))) {
		// The surface writes what the web's frame holds: the engine adds its fog and no more.
		EMISSION = frame_under_fog(web_laid, VERTEX, mat3(INV_VIEW_MATRIX), web_fog.a);
		ALBEDO = vec3(0.0);
	}
#endif
}

void light() {
	float nl = max(dot(NORMAL, LIGHT), 0.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	if (nl > 0.0) {
		vec3 irradiance = LIGHT_COLOR * ATTENUATION;
		DIFFUSE_LIGHT += irradiance * (nl / PI);
		SPECULAR_LIGHT += sun_glitter(
			NORMAL, VIEW, LIGHT, irradiance, ROUGHNESS, LIGHT_IS_DIRECTIONAL);
	}
#else
	// The same light, added as the web's encoded frame adds it.
	vec3 shining = LIGHT_COLOR;
	bool is_encoded = frame_is_encoded(LIGHT, LIGHT_IS_DIRECTIONAL, mat3(INV_VIEW_MATRIX), web_at,
		shining);
	vec3 gain = vec3(0.0);
	if (nl > 0.0) {
		vec3 irradiance = shining * ATTENUATION;
		gain = irradiance * (nl / PI) * web_albedo + sun_glitter(
			NORMAL, VIEW, LIGHT, irradiance, ROUGHNESS, LIGHT_IS_DIRECTIONAL);
	}
	frame_lay_light(gain, is_encoded, web_fog, web_laid, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
}
