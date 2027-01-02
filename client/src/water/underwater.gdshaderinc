// A veil over the view when the camera is under water, dimming each ray by its stretch of water.

#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/place.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"

const float BLIND_REACH = 14.0;

#ifdef VEIL_READS_DEPTH
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#endif
// Unit vector away from the planet's centre at the camera, in the planet's frame.
uniform vec3 up = vec3(0.0, 1.0, 0.0);
// Metres of water above the camera.
uniform float water_depth = 0.0;
// 0 at night to 1 by day.
uniform float daylight = 1.0;

varying vec3 view_ray;
varying vec3 up_view;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
	// In a headset the projection belongs to one eye while the view is the head's.
	vec4 target = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 1.0, 1.0);
	view_ray = target.xyz / target.w - EYE_OFFSET;
	up_view = mat3(VIEW_MATRIX) * turn_to_world(up);
}

void fragment() {
	vec3 direction = normalize(view_ray);
	float reach = BLIND_REACH;
	// With VEIL_READS_DEPTH defined, a ray ends at what it hits instead of at a fixed reach.
#ifdef VEIL_READS_DEPTH
	float z = texture(scene_depth, SCREEN_UV).x;
	vec4 hit = INV_PROJECTION_MATRIX
		* vec4(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, z), 1.0);
	reach = length(hit.xyz / max(hit.w, 1e-6) - EYE_OFFSET) / planet_unit;
#endif
	float elevation = dot(direction, normalize(up_view));
	// Only the stretch through water is dimmed, so a look up through the surface stays bright.
	float path = min(reach, water_depth / max(0.001, elevation));
	float sun = exp(-0.115 * water_depth) * (0.77 + 0.23 * elevation) * (0.08 + 0.92 * daylight);
	ALBEDO = to_display(mix(vec3(0.003, 0.025, 0.052), vec3(0.016, 0.24, 0.30), sun));
	ALPHA = (1.0 - exp(-0.248 * path)) * smoothstep(0.0, 0.14, water_depth);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	ALBEDO = frame_show(ALBEDO);
#endif
}
