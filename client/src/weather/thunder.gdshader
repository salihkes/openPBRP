// A lightning channel: ribbons that face each eye, with a white core and a violet halo.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/place.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"

uniform float flash = 0.0;
uniform float age = 0.0;

void vertex() {
	// NORMAL holds the channel's tangent; UV.x is the side and UV.y the thickness.
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tangent = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec3 side = cross(p, tangent);
	side /= max(length(side), 0.00001);
	// The ribbon's half width in metres, from its distance in metres.
	float radius = clamp(0.013 * length(p) / planet_unit, 0.18, 12.0) * planet_unit;
	POSITION = PROJECTION_MATRIX * vec4(p + side * radius * UV.x * UV.y, 1.0);
}

void fragment() {
	float d = abs(UV.x);
	float core = 1.0 - smoothstep(0.012, 0.115, d);
	float glow = exp(-4.9 * d) * (1.0 - d);
	float hot = exp(-age * 8.0);
	vec3 light = mix(vec3(0.58, 0.23, 1.0), vec3(0.31, 0.49, 1.0), hot) * (1.38 * glow)
		+ vec3(4.1, 4.5, 5.7) * core;
	ALBEDO = to_display(light);
	ALPHA = flash * UV2.x * min(1.0, 2.1 * UV.y) * exp(-age * UV2.y * 16.0);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	ALBEDO = frame_show(ALBEDO);
#endif
}
