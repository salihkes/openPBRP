// The sky for low quality and headsets: air worked out at the dome's vertices, clouds as one sheet.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#define CLOUD_LITE
#define HEAVENS_LITE
#include "res://src/sky/air.gdshaderinc"
#include "res://src/sky/heavens.gdshaderinc"
#include "res://src/sky/dome.gdshaderinc"
#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"

const float LIMB_CLEARANCE = 0.995;

varying vec3 ray;
varying vec3 near_light;
varying vec3 near_trans;
varying vec3 far_light;
varying vec3 far_trans;

// A direction that would strike the ground, lifted to just clear the limb. Vertices on both
// sides of the limb then carry the same air, and nothing dark bleeds across it.
vec3 clear_of_limb(vec3 d) {
	float distance = length(observer);
	if (distance <= 1.0 || !below_limb(d)) { return d; }
	vec3 up = observer / distance;
	vec3 side = d - up * dot(d, up);
	float dip = sqrt(1.0 - 1.0 / (distance * distance));
	return normalize(side / max(length(side), 0.0001) / distance - up * dip * LIMB_CLEARANCE);
}

void vertex() {
	ray = VERTEX;
	POSITION = dome_position(VERTEX, VIEW_MATRIX, PROJECTION_MATRIX);
	near_light = vec3(0.0);
	near_trans = vec3(1.0);
	far_light = vec3(0.0);
	far_trans = vec3(1.0);
	vec3 d = clear_of_limb(VERTEX);
	vec2 air = air_interval(observer, d, 1e5);
	if (air.y > air.x) {
		float sheet = sheet_distance(observer, d);
		float mid = sheet < 0.0 ? air.y : clamp(sheet, air.x, air.y);
		air_segment(observer, d, vec2(air.x, mid), air_steps, near_light, near_trans);
		air_segment(observer, d, vec2(mid, air.y), air_steps, far_light, far_trans);
	}
	float distance = length(observer);
	vec3 up = observer / max(distance, 0.001);
	far_light += far_trans * twilight_sky(up, d, sun_direction, dot(up, sun_direction))
		* upper_air(distance);
}

void fragment() {
	vec3 d = normalize(ray);
	float distance = length(observer);
	float sun_height = dot(observer, sun_direction) / max(distance, 0.001);
	vec4 clouds = cloud_sheet(observer, d, air_interval(observer, d, 1e5).y);
	vec3 glow = near_light + near_trans * (clouds.rgb + (1.0 - clouds.a) * far_light);
	vec3 behind = below_limb(d) ? floor_color(sun_height)
		: heavens(d, observer, air_presence(distance), sun_height, glow);
	ALBEDO = to_display((glow + near_trans * (1.0 - clouds.a) * far_trans * behind) * sky_energy);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// Writing alpha moves the dome behind the opaque pass, so hidden sky pixels cost nothing.
	ALPHA = 1.0;
#else
	// Drawn among the blended passes, where the frame holds what the web's does.
	ALBEDO = frame_show(ALBEDO);
#endif
}
