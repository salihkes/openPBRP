// Rain, snow and blowing snow around the viewer, with no particle state.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled,
	skip_vertex_transform, fog_disabled, shadows_disabled;

#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/place.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"
#include "res://src/weather/roof_map.gdshaderinc"

const float SPEED_LEVELS = 8.0;
// With far fewer drops than a desktop storm, each streak is drawn a little brighter.
const float RAIN_GAIN = 2.0;
// The least sky light on a raindrop, so rain is still seen at night.
const float RAIN_MIN_LIGHT = 0.08;
// The thinnest a streak is drawn: in pixels, and as a share of the view's height.
const float RAIN_MIN_PIXELS = 2.2;
const float RAIN_MIN_SHARE = 0.0031;
// How wide an arc ahead, in radians, takes the drops whose own place is under a roof.
const float VIEW_ARC = 1.9;

uniform bool flakes = false;
// Blowing snow: grains that hop along the ground in the wind instead of falling.
uniform bool drifting = false;
// Columns are east, up and south where the viewer stands, in the planet's frame.
uniform mat3 frame = mat3(1.0);
uniform vec3 origin = vec3(0.0);
// Size of the wrapped volume in metres and the height of its floor relative to the viewer.
uniform vec3 box = vec3(16.0, 12.0, 16.0);
uniform float box_floor = -3.0;
// Viewer travel in box sizes wrapped to one; wind drift and fall wrapped to SPEED_LEVELS.
uniform vec3 travel = vec3(0.0);
uniform vec3 wind_shift = vec3(0.0);
uniform float fall_shift = 0.0;
// Mean velocity of a drop in the frame, in metres per second.
uniform vec3 velocity = vec3(0.0, -8.0, 0.0);
uniform float amount = 1.0;
uniform float storm = 0.0;
// The ground under the viewer as a plane of the planet's frame: its normal and its distance
// from the centre.
uniform vec4 ground = vec4(0.0, 1.0, 0.0, -1e6);
uniform float haze = 0.0;
uniform float sky_light = 0.37;
uniform vec3 sun_light = vec3(1.0);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

varying flat float opacity;
varying flat float glint;
varying flat vec2 grain;
varying flat float forward;

float random_value(inout uint state) {
	state = state * 747796405u + 2891336453u;
	uint w = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float(((w >> 22u) ^ w) >> 8u) / 16777216.0;
}

// Pressure front, cross-flow and vertical roll of the gusting air at a point.
vec3 air_gust(vec3 point, float t) {
	vec3 gust_point = point * (TAU / 512.0);
	vec3 phase = vec3(
		dot(gust_point, vec3(11.0, -14.0, 7.0)), dot(gust_point, vec3(5.0, 8.0, -17.0)),
		dot(gust_point, vec3(-29.0, 12.0, 21.0)));
	vec3 wave = sin(phase + vec3(-0.51, 0.44, -0.83) * t);
	vec3 eddy = sin(phase.zxy * 2.0 + wave.yzx * 1.42 + vec3(0.87, -0.72, 1.11) * t);
	return vec3(0.50 + dot(wave, vec3(0.23, 0.16, 0.11)), 0.63 * wave.y + 0.37 * eddy.y,
		0.66 * wave.z + 0.34 * eddy.x);
}

// One box width aside, somewhere in the arc around a direction of the frame.
vec3 next_box(vec3 ahead, float share) {
	float bearing = atan(ahead.z, ahead.x) + (share - 0.5) * VIEW_ARC;
	return vec3(round(cos(bearing)), 0.0, round(sin(bearing))) * box;
}

void vertex() {
	uint state = uint(INSTANCE_ID) * 2654435761u + 977u;
	float size = random_value(state);
	float roll = random_value(state);
	vec3 seed = vec3(random_value(state), random_value(state), random_value(state));
	float shown = step(random_value(state), amount);
	// Heavier drops fall faster and drift less; both rates are whole steps so the wrap is seamless.
	float fall_rate = (5.0 + floor(size * SPEED_LEVELS)) / SPEED_LEVELS;
	float drift_rate = (flakes ? 8.0 - floor(size * 2.0) : 7.0 - floor(size * 3.0)) / SPEED_LEVELS;
	// A drop's place is its number, the distance fallen and the wind's drift, wrapped in the box.
	vec3 cell = fract(
		seed + wind_shift * drift_rate - vec3(0.0, fall_shift * fall_rate, 0.0) - travel);
	vec3 local = vec3((cell.x - 0.5) * box.x, box_floor + cell.y * box.y, (cell.z - 0.5) * box.z);
	vec3 world = origin + frame * local;
	bool is_covered = is_roofed(world, 0.0);
	if (is_covered) {
		world += frame * next_box(turn_to_planet(-INV_VIEW_MATRIX[2].xyz) * frame, roll);
		is_covered = is_roofed(world, 0.0) || !is_on_roof_map(roof_spot(world - roof_origin));
	}

	vec3 air = air_gust(world, TIME);
	float tumble = TIME * (2.6 + size * 3.7 + 1.7 * roll) + roll * TAU;
	float turbulence = (0.25 + 0.35 * storm) * (flakes ? 1.0 : 0.3);
	vec3 sway = vec3(air.y, 0.5 * air.z, air.x - 0.5) * turbulence;
	if (flakes) {
		sway += vec3(0.16 * sin(tumble), 0.08 * cos(1.52 * tumble), 0.12 * cos(1.3 * tumble));
	}
	world += frame * sway;
	if (drifting) {
		float hop = fract(roll + TIME * (1.25 + size * 1.45));
		float lift = 0.05 + 4.0 * hop * (1.0 - hop) * (0.14 + size * size) * (0.52 + 0.51 * air.x);
		world += ground.xyz * (lift - dot(ground.xyz, world) + ground.w);
	}

	// The drop's place in view space, in metres whatever the scene's units are.
	vec3 center = (VIEW_MATRIX * vec4(to_world(world), 1.0)).xyz / planet_unit;
	vec3 fall = frame * (velocity * vec3(drift_rate, fall_rate, drift_rate));
	float speed = length(fall);
	vec3 axis = mat3(VIEW_MATRIX) * turn_to_world(fall / max(speed, 0.001));
	grain = vec2(size, tumble);
	opacity = 0.0;
	glint = 0.0;
	forward = clamp(
		dot(normalize(center), mat3(VIEW_MATRIX) * turn_to_world(sun_direction)), 0.0, 1.0);
	VERTEX = vec3(0.0, 0.0, 1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	float range = length(center);
	bool above_ground = dot(ground.xyz, world) > ground.w;
	bool in_view = center.z < -0.4 && range < 40.0;
	if (shown > 0.5 && in_view && above_ground && !is_covered) {
		vec2 path = axis.xy - center.xy * axis.z / center.z;
		float projected = length(path);
		vec2 along = projected > 0.001 ? path / projected : vec2(0.0, -1.0);
		vec2 across = vec2(-along.y, along.x);
		float pixel = -2.0 * center.z / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
		vec2 q = UV - 0.5;
		vec2 offset;
		opacity = smoothstep(0.4, 1.4, -center.z) * (1.0 - smoothstep(21.0, 40.0, range));
		opacity *= exp(-range * haze);
		float pitch = sin(tumble);
		float flicker = sin(tumble * 1.92 + roll * TAU);
		if (flakes) {
			float width = (0.0083 + 0.030 * size * size) * (0.88 + 0.12 * pitch);
			float optical = max(width, pixel * 2.2);
			float shutter = (0.0027 + 0.0016 * roll) * (drifting ? 2.4 : 1.0);
			float trail = min(
				pixel * VIEWPORT_SIZE.y * (drifting ? 0.047 : 0.027), shutter * projected * speed);
			opacity *= min(0.94, pow(width / optical, 1.39)) * (0.87 + 0.12 * flicker);
			if (drifting) { opacity *= 0.43 + 0.57 * air.x; }
			glint = smoothstep(0.91, 1.0, pitch) * smoothstep(0.48, 0.96, flicker);
			offset = across * q.x * optical + along * q.y * (optical + trail);
		} else {
			float diameter = 0.001 * mix(0.52, mix(1.45, 4.15, amount), size * size);
			float thinnest = pixel * max(RAIN_MIN_PIXELS, VIEWPORT_SIZE.y * RAIN_MIN_SHARE);
			float width = max(thinnest, diameter * 2.03);
			float length_m = (0.012 + 0.006 * roll) * projected * speed;
			float streak = clamp(length_m, width, max(width, pixel * VIEWPORT_SIZE.y * 0.034));
			offset = across * q.x * width + along * q.y * streak;
			opacity *= clamp(3.83 * diameter / width, 0.55, 0.90) * (0.83 + 0.16 * flicker);
			glint = smoothstep(0.61, 1.0, pitch);
		}
		VERTEX = (center + vec3(offset, 0.0)) * planet_unit;
	}
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float mask;
	vec3 color;
	float phase;
	float ambient = sky_light;
	if (flakes) {
		vec2 uv = mat2(vec2(cos(grain.y), sin(grain.y)), vec2(-sin(grain.y), cos(grain.y))) * q;
		float a = length(uv * vec2(1.13, 1.03) + vec2(0.14, -0.09)) - 0.65;
		float b = length(uv + vec2(-0.31, 0.04)) - (0.33 + 0.13 * grain.x);
		float c = length(uv + vec2(0.04, 0.29)) - 0.44;
		mask = 1.0 - smoothstep(-0.17, 0.25, min(a, min(b, c)));
		color = vec3(0.82, 0.9, 0.99);
		phase = 0.71 + 0.47 * forward + glint * 1.28;
	} else {
		float taper = sqrt(max(0.0, 1.0 - q.y * q.y));
		float radial = abs(q.x) / max(0.01, taper);
		mask = (1.0 - smoothstep(0.09, 1.0, radial)) * taper * (0.77 + 0.23 * q.y);
		color = vec3(0.56, 0.66, 0.71) * RAIN_GAIN * (0.83 + 0.33 * smoothstep(0.60, 0.94, q.y));
		ambient = max(sky_light, RAIN_MIN_LIGHT);
		phase = 0.48 + 3.1 * pow(forward, 5.0) + glint * 0.26;
	}
	ALPHA = mask * opacity;
	if (ALPHA < 0.002) { discard; }
	ALBEDO = to_display(color * (ambient * (1.0 + glint * 0.43) + sun_light * phase / PI));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	ALBEDO = frame_show(ALBEDO);
#endif
}
