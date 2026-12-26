// Water for low quality and headsets: the same waves, with plain transparency for refraction.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

#include "res://src/water/waves.gdshaderinc"
#include "res://src/sky/display.gdshaderinc"

const vec3 BODY = vec3(0.020, 0.095, 0.125);

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 radial = normalize(p);
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (abs(dot(n, radial)) > 0.985) {
		n = radial;
		if (!FRONT_FACING && length(INV_VIEW_MATRIX[3].xyz) > length(p) + 0.7) { discard; }
		NORMAL = mat3(VIEW_MATRIX) * n;
	}
	float footprint = max(length(dFdx(VERTEX)), length(dFdy(VERTEX)));
	vec3 swell;
	float wind_force;
	vec3 slope_view = mat3(VIEW_MATRIX) * sheet_slope(p, n, footprint, swell, wind_force);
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
}

void light() {
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	if (nl > 0.0) {
		vec3 irradiance = LIGHT_COLOR * ATTENUATION;
		DIFFUSE_LIGHT += irradiance * (nl / PI);
		SPECULAR_LIGHT += sun_glitter(
			NORMAL, VIEW, LIGHT, irradiance, ROUGHNESS, LIGHT_IS_DIRECTIONAL);
	}
}
