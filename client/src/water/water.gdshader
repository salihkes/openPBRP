// Water for medium and high quality: the bed refracted through the surface, sky and sun off it.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

#include "res://src/water/waves.gdshaderinc"
#include "res://src/sky/display.gdshaderinc"

const vec3 ABSORPTION = vec3(0.932, 0.446, 0.497);
const vec3 SHALLOW_BODY = vec3(0.035, 0.113, 0.09);
const vec3 DEEP_BODY = vec3(0.014, 0.086, 0.154);
// Metres of depth by which a regional sea has its deepest colour; nothing measures past it.
const float DEEP_WATER = 17.0;
// Metres of depth at which the caustics have faded out.
const float CAUSTICS_DEPTH = 4.5;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
// High quality traces the shore's reflection through the depth buffer.
uniform bool trace_shore = false;
// The environment's exposure, which the frame's colours already carry.
uniform float frame_exposure = 1.0;

float view_depth(vec2 uv, mat4 inv_proj) {
	float z = textureLod(scene_depth, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z * 2.0 - 1.0;
#endif
	return (inv_proj[2].z * z + inv_proj[3].z) / (inv_proj[2].w * z + inv_proj[3].w);
}

// 1.0 where nothing solid was drawn: the depth buffer still holds the far plane there.
float open_sky(vec2 uv) {
	return step(textureLod(scene_depth, uv, 0.0).r, 0.0);
}

vec2 project_uv(vec3 view_pos, mat4 proj) {
	vec4 clip = proj * vec4(view_pos, 1.0);
	return clip.xy / clip.w * 0.5 + 0.5;
}

vec3 scene_light(vec2 uv) {
	return frame_to_light(textureLod(scene_color, uv, 0.0).rgb, frame_exposure);
}

// Marches the reflected ray through the depth buffer; alpha is how far the hit can be trusted.
vec4 shore_reflection(vec3 origin, vec3 direction, mat4 proj, mat4 inv_proj, vec2 distortion) {
	float step_size = 0.32;
	float previous = 0.106;
	for (int i = 0; i < 18; i++) {
		float travel = previous + step_size;
		vec3 sample_pos = origin + direction * travel;
		if (sample_pos.z > -0.18) { break; }
		vec2 uv = project_uv(sample_pos, proj);
		if (any(lessThanEqual(uv, vec2(0.002))) || any(greaterThanEqual(uv, vec2(0.998)))) {
			break;
		}
		if (view_depth(uv, inv_proj) - sample_pos.z > 0.0) {
			float low = previous;
			float high = travel;
			for (int refine = 0; refine < 5; refine++) {
				float mid = 0.5 * (low + high);
				vec3 midway = origin + direction * mid;
				if (view_depth(project_uv(midway, proj), inv_proj) > midway.z) {
					high = mid;
				} else {
					low = mid;
				}
			}
			vec3 hit = origin + direction * high;
			uv = project_uv(hit, proj);
			float gap = abs(view_depth(uv, inv_proj) - hit.z);
			float confidence = 1.0 - smoothstep(0.28, 0.71 + 0.42 * step_size, gap);
			vec2 edge = min(uv, 1.0 - uv);
			confidence *= smoothstep(0.006, 0.07, min(edge.x, edge.y));
			confidence *= smoothstep(0.23, 0.80, high);
			uv = clamp(uv + distortion * smoothstep(0.0, 7.1, high), vec2(0.001), vec2(0.999));
			return vec4(scene_light(uv), confidence);
		}
		previous = travel;
		step_size *= 1.23;
	}
	// With no near bank in the way, keep the far shore along the reflected ray.
	if (direction.z < -0.05) {
		vec2 uv = project_uv(direction, proj) + distortion;
		vec2 edge = min(uv, 1.0 - uv);
		float fade = smoothstep(0.0, 0.08, min(edge.x, edge.y));
		float range = -view_depth(clamp(uv, vec2(0.001), vec2(0.999)), inv_proj);
		fade *= smoothstep(max(14.2, -origin.z), max(21.2, -origin.z * 1.3), range);
		// Open sky is not in the frame; the engine's own reflection covers it.
		fade *= 1.0 - open_sky(clamp(uv, vec2(0.001), vec2(0.999)));
		if (fade > 0.0) { return vec4(scene_light(uv), fade); }
	}
	return vec4(0.0);
}

// Scattered light from shallow sand, the outer shelf, then blue water beyond the drop-off.
vec3 sea_light(vec3 body, vec3 p, float depth) {
	vec3 flow = sin(p * 0.079 + 1.7 * sin(p.yzx * 0.033));
	float shoal = depth * (1.0 + 0.065 * dot(flow, vec3(0.47, 0.30, 0.23)));
	vec3 clear = mix(vec3(0.046, 0.536, 0.442), vec3(0.008, 0.297, 0.371),
		smoothstep(0.55, 4.5, shoal));
	clear = mix(clear, vec3(0.004, 0.098, 0.247), smoothstep(3.0, 9.2, shoal));
	clear = mix(clear, vec3(0.003, 0.036, 0.124), smoothstep(8.0, DEEP_WATER, shoal));
	vec3 cold = mix(vec3(0.202, 0.435, 0.514), vec3(0.046, 0.164, 0.231),
		smoothstep(0.4, 6.0, shoal));
	cold = mix(cold, vec3(0.012, 0.059, 0.106), smoothstep(4.5, 15.0, shoal));
	body = mix(mix(body, clear, currents.x), cold, currents.y);
	float shelf = currents.z + currents.w;
	if (shelf > 0.0) {
		float tropics = currents.w / shelf;
		vec3 sand = mix(vec3(0.137, 0.440, 0.337), vec3(0.111, 0.583, 0.486), tropics);
		vec3 jade = mix(vec3(0.023, 0.218, 0.199), vec3(0.011, 0.341, 0.361), tropics);
		vec3 blue = mix(vec3(0.006, 0.101, 0.144), vec3(0.005, 0.123, 0.206), tropics);
		vec3 deep = mix(vec3(0.005, 0.043, 0.085), vec3(0.003, 0.048, 0.121), tropics);
		vec3 water = mix(sand, jade, smoothstep(0.65, 4.55, shoal));
		water = mix(water, blue, smoothstep(3.4, 9.7, shoal));
		water = mix(water, deep, smoothstep(8.4, DEEP_WATER, shoal));
		body = mix(body, water, shelf);
	}
	return body;
}

// Interference on the seabed fades before individual streaks get smaller than a pixel.
float caustics(vec3 point, float footprint, float depth) {
	float strength = (1.0 - smoothstep(0.022, 0.14, footprint))
		* smoothstep(0.05, 0.48, depth) * (1.0 - smoothstep(1.7, CAUSTICS_DEPTH, depth));
	if (strength < 0.002) { return 0.0; }
	vec3 phase = vec3(0.64, -0.81, 0.43) * wave_time;
	vec3 warp = sin(point.yzx * 2.5 + phase) + cos(point.zxy * 1.38 - phase);
	vec3 ripples = sin(point * 4.9 + 1.7 * warp);
	float band = abs(ripples.x + ripples.y + ripples.z);
	return (1.0 - smoothstep(0.035, 0.24, band)) * strength;
}

// At grazing angles the view ray can pass over the shelf. Bracket the bed by probing
// down through the water, sampling only visible opaque geometry.
float shelf_depth(vec3 point, vec3 up, mat4 proj, mat4 inv_proj, float fallback) {
	float eye_height = -dot(point, up);
	float low = 0.0;
	float high = DEEP_WATER;
	float a = fallback;
	float b = -2.0;
	for (int i = 0; i < 4; i++) {
		float drop = 0.5 * (low + high);
		vec3 sample_pos = point - drop * up;
		vec2 uv = project_uv(sample_pos, proj);
		vec2 screen = clamp(uv, vec2(0.002), vec2(0.998));
		vec4 ray = inv_proj * vec4(screen * 2.0 - 1.0, 1.0, 1.0);
		vec3 hit = ray.xyz * (view_depth(screen, inv_proj) / ray.z);
		float gap = -dot(hit, up) - (eye_height + drop);
		if (gap >= 0.0) {
			low = drop;
			a = gap;
		} else {
			high = drop;
			b = max(-drop, gap);
		}
	}
	return mix(low, high, a / max(a - b, 0.001));
}

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 radial = normalize(p);
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	// A waterfall keeps its own slope; open water follows the sphere.
	if (abs(dot(n, radial)) > 0.985) {
		n = radial;
		if (!FRONT_FACING && length(INV_VIEW_MATRIX[3].xyz) > length(p) + 0.7) { discard; }
		NORMAL = mat3(VIEW_MATRIX) * n;
	}
	float footprint = max(length(dFdx(VERTEX)), length(dFdy(VERTEX)));
	vec3 swell;
	float wind_force;
	vec3 slope_view = mat3(VIEW_MATRIX) * sheet_slope(p, n, footprint, swell, wind_force);
	vec3 swell_view = mat3(VIEW_MATRIX) * swell;
	if (dot(NORMAL, VIEW) < 0.0) { NORMAL = -NORMAL; }
	if (!FRONT_FACING) { slope_view = -slope_view; swell_view = -swell_view; }
	// A steady mirror for the traced reflection; the capillary waves only refract its sample.
	vec3 mirror_normal = normalize(NORMAL - 0.6 * swell_view);
	NORMAL = normalize(NORMAL - slope_view);

	float reach = max(0.0, VERTEX.z - view_depth(SCREEN_UV, INV_PROJECTION_MATRIX));
	float column = min(reach, 26.5);
	// Refract the bed. An offset that lands on something in front of the water keeps its own ray.
	vec2 offset = slope_view.xy * min(column, 2.83) * 0.0621;
	vec2 through_uv = clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999));
	if (view_depth(through_uv, INV_PROJECTION_MATRIX) > VERTEX.z) { through_uv = SCREEN_UV; }
	vec3 bed = scene_light(through_uv);
	vec3 absorption = mix(ABSORPTION, vec3(0.95, 0.415, 0.342), currents.x);
	float shelf = currents.z + currents.w;
	absorption = absorption * (1.0 - shelf) + currents.z * vec3(0.94, 0.422, 0.458)
		+ currents.w * vec3(0.92, 0.372, 0.324);
	vec3 transmitted = exp(-column * absorption);
	float incident = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - incident, 5.0);
	vec3 body = mix(SHALLOW_BODY, DEEP_BODY, smoothstep(4.4, 15.9, column));
	if (FRONT_FACING && currents.x + currents.y + shelf > 0.0) {
		// Separate vertical depth from the path through the water at oblique viewing angles.
		vec3 toward = mat3(INV_VIEW_MATRIX) * VIEW;
		float path = reach / max(VIEW.z, 0.05);
		float angle = dot(radial, toward);
		float depth = path * max(0.18, angle);
		// Steep reef edges also need the vertical estimate from higher viewing angles.
		float direct = mix(0.82, 0.93, shelf);
		if (angle < direct && depth > 0.15) {
			float under = shelf_depth(VERTEX, mat3(VIEW_MATRIX) * radial,
				PROJECTION_MATRIX, INV_PROJECTION_MATRIX, depth);
			float blend = smoothstep(mix(0.34, 0.72, shelf), direct, angle);
			depth = mix(under, min(depth, DEEP_WATER), blend);
			depth += 10.0 * (1.0 - smoothstep(0.0, 0.30, angle)) * smoothstep(2.0, 9.0, -VERTEX.z);
		}
		body = sea_light(body, p, depth);
		float clarity = currents.x * (1.0 - shelf) + 0.6 * currents.z + currents.w;
		if (clarity > 0.0 && depth < CAUSTICS_DEPTH) {
			float glint = caustics(p - toward * path, footprint, depth);
			bed *= 1.0 + (0.45 * clarity * (1.0 - rain)) * glint;
		}
	}
	float roughness = 0.19 + 0.10 * wind_force + 0.080 * rain;
	vec3 reflected_ray = reflect(-VIEW, mirror_normal);
	vec3 albedo = (1.0 - transmitted) * body * (1.0 - fresnel);
	vec3 emission = bed * transmitted * (1.0 - fresnel);
	float window = 1.0;
	METALLIC = 0.0;
	ROUGHNESS = roughness;
	SPECULAR = 0.31;
	RADIANCE = vec4(0.0);
	if (!FRONT_FACING) {
		// From below, the sky shows inside Snell's window; outside it the bed is mirrored.
		float air_sin_sq = 1.333 * 1.333 * (1.0 - incident * incident);
		float air_cos = sqrt(max(0.0, 1.0 - air_sin_sq));
		float mirrored = 0.0204 + 0.9796 * pow(1.0 - air_cos, 5.0);
		float path = max(0.0, dot(reflect(-VIEW, NORMAL), NORMAL));
		vec3 inside = body * (0.22 + path * 0.54);
		if (trace_shore) {
			vec4 floor_hit = shore_reflection(VERTEX + mirror_normal * 0.08, reflected_ray,
				PROJECTION_MATRIX, INV_PROJECTION_MATRIX, slope_view.xy * 0.18);
			inside = mix(inside, floor_hit.rgb, floor_hit.a);
		}
		albedo = body * 0.035;
		emission = mix(bed, inside, mirrored);
		RADIANCE = vec4(0.0, 0.0, 0.0, 1.0);
		// The sky is drawn after the frame was copied, so open sky shows through the surface.
		float sky = open_sky(through_uv);
		emission = mix(emission, inside * mirrored, sky);
		window = mix(1.0, mirrored, sky);
	} else if (trace_shore && fresnel > 0.022 && column > 0.027 && length(VERTEX) < 319.0) {
		RADIANCE = shore_reflection(VERTEX + mirror_normal * 0.08, reflected_ray,
			PROJECTION_MATRIX, INV_PROJECTION_MATRIX, slope_view.xy * 0.18);
	}
	ALBEDO = to_display(albedo);
	EMISSION = to_display(emission);
	ALPHA = smoothstep(0.0035, 0.097, column) * window;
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
