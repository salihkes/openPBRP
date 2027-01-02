// Short sprays where rain meets the ground near the viewer, with no particle state.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled,
	skip_vertex_transform, fog_disabled, shadows_disabled;

#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/place.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"
#include "res://src/weather/roof_map.gdshaderinc"

const float LIFE = 0.124;
// Paving this close above the ground is no roof over it.
const float ROOF_CLEARANCE = 1.0;

// Columns are east, up and south where the viewer stands, in the planet's frame.
uniform mat3 frame = mat3(1.0);
// The point of the ground under the viewer, and how the ground rises to the east and south.
uniform vec3 ground_point = vec3(0.0);
uniform vec2 ground_slope = vec2(0.0);
uniform float reach = 9.0;
uniform float amount = 1.0;
uniform float sky_light = 0.37;

varying flat float opacity;
varying flat float age;
varying flat float spread;

float random_value(inout uint state) {
	state = state * 747796405u + 2891336453u;
	uint w = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float(((w >> 22u) ^ w) >> 8u) / 16777216.0;
}

void vertex() {
	uint state = uint(INSTANCE_ID) * 2654435761u + 31u;
	float offset = random_value(state);
	float clock = TIME * (0.9 + 0.5 * random_value(state)) / (LIFE * 4.0) + offset;
	// Each quad is reborn at a new place every cycle.
	state ^= uint(floor(clock)) * 362437u;
	float bearing = TAU * random_value(state);
	float distance = reach * sqrt(random_value(state));
	spread = random_value(state);
	float shown = step(random_value(state), amount);
	age = fract(clock) * 4.0;
	vec2 flat_place = distance * vec2(cos(bearing), sin(bearing));
	vec3 local = vec3(flat_place.x, dot(flat_place, ground_slope) + 0.02, flat_place.y);
	vec3 world = ground_point + frame * local;
	// The spray's place in view space, in metres whatever the scene's units are.
	vec3 center = (VIEW_MATRIX * vec4(to_world(world), 1.0)).xyz / planet_unit;
	vec3 up = mat3(VIEW_MATRIX) * turn_to_world(frame[1]);
	opacity = 0.0;
	VERTEX = vec3(0.0, 0.0, 1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	bool is_live = shown > 0.5 && age < 1.0 && center.z < -0.4;
	if (is_live && !is_roofed(world, ROOF_CLEARANCE)) {
		vec2 q = UV - 0.5;
		vec3 side = normalize(cross(up, center));
		opacity = smoothstep(0.27, 0.82, spread) * (1.0 - smoothstep(0.5, 1.0, age)) * 0.61;
		opacity *= 1.0 - smoothstep(reach * 0.6, reach, distance);
		VERTEX = (center + side * q.x * 0.10 + up * (1.0 - UV.y) * 0.064) * planet_unit;
	}
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float lift = 4.0 * age * (1.0 - age);
	float width = age * (0.45 + 0.42 * spread);
	vec2 point = vec2(q.x, 1.0 - UV.y);
	float a = length((point - vec2(-width, lift * 0.52)) * vec2(1.0, 1.31));
	float b = length((point - vec2(width * 0.71, lift * 0.79)) * vec2(1.0, 1.34));
	float c = length((point - vec2(width * 0.28, lift * 0.32)) * vec2(1.0, 1.8));
	float mask = 1.0 - smoothstep(0.04, 0.18, min(a, min(b, c)));
	ALPHA = mask * opacity;
	if (ALPHA < 0.002) { discard; }
	ALBEDO = to_display(vec3(0.65, 0.74, 0.81) * sky_light * 1.6);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	ALBEDO = frame_show(ALBEDO);
#endif
}
