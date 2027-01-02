// Swell, ripples, rain rings and wakes on a sphere of water, in metres in the planet's frame.

#include "res://src/sky/place.gdshaderinc"

const int MAX_WAKES = 24;
const float WAKE_REACH = 8.85;
const float WAKE_LEVEL_BAND = 0.32;

uniform vec3 surface_wind = vec3(0.0);
uniform float rain = 0.0;
// Seconds on the shared clock, wrapped by the controller.
uniform float wave_time = 0.0;
uniform int wake_count = 0;
// xyz where a swimmer disturbed the surface, w seconds since.
uniform vec4 wake_events[24];
uniform float wake_strengths[24];
uniform float sea_radius = 0.0;
// Off, every sea is the same water; on, its colour follows the regions below.
uniform bool regional_seas = false;

// Warm, polar, temperate and tropical water. Classify vertices before the chords dip below sea.
varying vec4 currents;

// The northern shelf crosses the date line. The southern arm narrows at the island passage.
vec2 shelf_currents(vec2 meridian, float latitude_sine) {
	float north = smoothstep(0.055, 0.285, latitude_sine);
	float upper = smoothstep(0.35, 0.64, dot(meridian, vec2(0.26724, -0.96363)));
	upper *= 1.0 - smoothstep(0.827, 0.897, latitude_sine);
	float lower = smoothstep(0.64, 0.85, dot(meridian, vec2(0.62932, -0.77715)));
	float channel = smoothstep(0.474, 0.621, meridian.x);
	lower *= mix(channel, 1.0, smoothstep(-0.242, 0.018, latitude_sine));
	lower *= smoothstep(-0.80, -0.624, latitude_sine);
	return vec2(north * upper, (1.0 - north) * lower);
}

void vertex() {
	currents = vec4(0.0);
	if (regional_seas) {
		vec3 position = to_planet((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
		vec3 up = position / max(length(position), 0.001);
		// Every sheet of water is modelled about the planet's centre, so its own vertices give
		// the height exactly wherever the planet stands.
		float radius = length(VERTEX);
		// A dot product with the basin's central meridian crosses the date line continuously.
		vec2 meridian = up.xz / max(length(up.xz), 0.01);
		float west = dot(meridian, vec2(-0.45399, -0.89101));
		float bend = 0.17 * (1.0 - west);
		float warm = smoothstep(0.54, 0.79, west)
			* smoothstep(-0.945, -0.835, up.y - 0.4 * bend)
			* (1.0 - smoothstep(-0.125, 0.155, up.y + bend));
		float polar = smoothstep(0.918, 0.967, abs(up.y));
		float elevation = abs(radius - sea_radius);
		vec2 basins = vec2(warm, polar) * (1.0 - smoothstep(0.015, 0.25, elevation));
		// Half a millimetre allows for mesh rounding without tinting elevated streams and lakes.
		currents = vec4(basins, shelf_currents(meridian, up.y) * step(elevation, 0.0005));
	}
}

float water_hash(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	h += dot(h, h.yzx + 19.19);
	return fract((h.x + h.y) * h.z);
}

vec2 wave_gradient(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 w = f * f * (3.0 - 2.0 * f);
	float a = water_hash(i);
	float b = water_hash(i + vec2(1.0, 0.0));
	float c = water_hash(i + vec2(0.0, 1.0));
	float d = water_hash(i + vec2(1.0));
	return 6.0 * f * (1.0 - f) * vec2(mix(b - a, d - c, w.y), mix(c - a, d - b, w.x));
}

// One drop per cell and cycle; its ring dies inside the cell boundary.
vec2 rain_impact(vec2 p, float time, float texel) {
	vec2 cell = floor(p);
	float seed = water_hash(cell + vec2(4.7, 11.3));
	float clock = time * (0.71 + 0.37 * seed) + seed;
	float event = floor(clock);
	float gate = water_hash(cell + vec2(event * 0.87, 19.8));
	vec2 center = 0.26
		+ 0.48 * vec2(water_hash(cell + event + 9.3), water_hash(cell - event + 2.7));
	vec2 offset = fract(p) - center;
	float age = fract(clock);
	float radius = length(offset);
	float width = 0.022 + 0.031 * age;
	float wave = (radius - (0.19 + 0.095 * seed) * age) / max(width, texel * 1.45);
	float packet = exp(-wave * wave) * sin(wave * 3.3) * clamp(width / max(texel, width), 0.0, 1.0);
	float active = smoothstep(gate - 0.08, gate + 0.08, rain);
	float envelope = smoothstep(0.0, 0.11, age) * (1.0 - smoothstep(0.35, 0.98, age));
	return offset / max(radius, 0.001) * packet * envelope * active;
}

// Surface slope in one projection. footprint is the size of a pixel on the water in metres.
vec2 plane_waves(vec2 p, vec2 wind, float wind_force, float footprint, out vec2 swell) {
	vec2 along = normalize(wind + vec2(0.086, 0.051));
	mat2 basis = mat2(along, vec2(-along.y, along.x));
	vec2 q = transpose(basis) * p;
	float t = wave_time;
	float detail = 1.0 - smoothstep(0.0425, 0.239, footprint);

	// Short crests travel downwind across a longer, irregular swell.
	vec2 broad = wave_gradient(q * vec2(1.58, 0.79) - vec2(0.68 * t, 0.13 * t));
	vec2 crests = wave_gradient(q * vec2(4.46, 2.60) - vec2(2.0 * t, -0.48 * t) + 0.79 * broad);
	swell = basis * (broad * vec2(0.035, 0.026)) * (0.55 + 2.1 * wind_force);
	vec2 slope = swell + basis * crests * detail * (0.012 + 0.037 * wind_force);
	slope += 0.012 * detail * wave_gradient(p * 4.86 + vec2(t * 1.25, -t * 1.14));

	if (rain * detail > 0.002) {
		mat2 turned = mat2(vec2(0.81, 0.5864), vec2(-0.5864, 0.81));
		vec2 drops = rain_impact(p * 1.89, t, footprint * 1.89)
			+ 0.74 * turned
			* rain_impact(transpose(turned) * p * 2.91 + 5.1, t * 1.27, footprint * 2.91);
		slope += drops * (0.12 + 0.18 * rain) * detail;
	}
	return slope;
}

float wake_ring(float distance, float age, float strength) {
	float front = distance - 2.745 * age;
	float width = 0.354 + age * 0.266;
	float envelope = exp(-front * front / (width * width));
	float damping = exp(-1.12 * age) * smoothstep(0.0, 0.10, age)
		* (1.0 - smoothstep(2.0, 2.7, age));
	return strength * damping * envelope * sin(front * 10.73) * 0.44;
}

vec3 wake_slope(vec3 place, vec3 n) {
	vec3 slope = vec3(0.0);
	for (int i = 0; i < MAX_WAKES; i++) {
		if (i >= wake_count) { break; }
		vec3 offset = place - wake_events[i].xyz;
		float height = dot(offset, n);
		if (dot(offset, offset) > WAKE_REACH * WAKE_REACH || abs(height) > WAKE_LEVEL_BAND) {
			continue;
		}
		offset -= n * height;
		float d = length(offset);
		slope += offset / max(d, 0.14) * wake_ring(d, wake_events[i].w, wake_strengths[i]);
	}
	return slope;
}

// Slope of the surface at p (from the planet's centre) with unit normal n, in the planet's frame.
// swell is the broad part alone, for a steadier mirror.
vec3 sheet_slope(vec3 p, vec3 n, float footprint, out vec3 swell, out float wind_force) {
	vec3 wind = surface_wind - n * dot(surface_wind, n);
	wind_force = smoothstep(0.0, 6.6, length(wind));
	float fade = 1.0 - smoothstep(0.177, 0.744, footprint);
	vec3 slope = vec3(0.0);
	swell = vec3(0.0);
	if (fade <= 0.0) { return slope; }
	// Three fixed projections are blended, so no seam crosses a sea.
	vec3 weight = n * n;
	weight *= weight;
	weight /= weight.x + weight.y + weight.z;
	for (int i = 0; i < 3; i++) {
		if (weight[i] < 0.002) { continue; }
		int a = (i + 1) % 3;
		int b = (i + 2) % 3;
		vec2 band;
		vec2 s = plane_waves(vec2(p[a], p[b]), vec2(wind[a], wind[b]), wind_force, footprint, band);
		slope[a] += weight[i] * s.x;
		slope[b] += weight[i] * s.y;
		swell[a] += weight[i] * band.x;
		swell[b] += weight[i] * band.y;
	}
	slope += wake_slope(p, n);
	swell = (swell - n * dot(n, swell)) * fade;
	return (slope - n * dot(n, slope)) * fade;
}

// The sun's glitter: a specular lobe wide enough to survive the web renderer's resolution.
vec3 sun_glitter(vec3 normal, vec3 view, vec3 light, vec3 irradiance, float roughness,
		bool directional) {
	float nl = max(dot(normal, light), 0.0);
	vec3 half_vec = normalize(light + view);
	float nh = clamp(dot(normal, half_vec), 0.0, 1.0);
	float vh = clamp(dot(view, half_vec), 0.0, 1.0);
	float nv = max(dot(normal, view), 0.035);
	float width = directional ? max(0.10, 0.60 * roughness) : max(0.43, 0.20 + 0.65 * roughness);
	float a2 = width * width * width * width;
	float denom = 1.0 + (a2 - 1.0) * nh * nh;
	float distribution = a2 / (PI * denom * denom);
	float k = 0.5 * width * width;
	float visibility = 0.25 / ((nv * (1.0 - k) + k) * (nl * (1.0 - k) + k));
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - vh, 5.0);
	vec3 reflected = irradiance * (nl * distribution * visibility * fresnel);
	float peak = max(reflected.r, max(reflected.g, reflected.b));
	return reflected / (1.0 + peak / (directional ? 3.6 : 0.82));
}
