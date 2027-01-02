// The sky for medium and high quality: marched clouds and air for every pixel of the dome.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://src/sky/air.gdshaderinc"
#include "res://src/sky/heavens.gdshaderinc"
#include "res://src/sky/dome.gdshaderinc"
#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"

varying vec3 ray;

void vertex() {
	ray = VERTEX;
	POSITION = dome_position(VERTEX, VIEW_MATRIX, PROJECTION_MATRIX);
}

void fragment() {
	vec3 d = normalize(ray);
	float distance = length(observer);
	vec3 up = observer / max(distance, 0.001);
	float sun_height = dot(up, sun_direction);
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 radiance;
	vec3 trans;
	atmosphere(observer, d, 1e5, 0.32 + 0.36 * grain, radiance, trans);
	radiance += trans * twilight_sky(up, d, sun_direction, sun_height) * upper_air(distance);
	vec3 behind = below_limb(d) ? floor_color(sun_height)
		: heavens(d, observer, air_presence(distance), sun_height, radiance);
	ALBEDO = to_display((radiance + trans * behind) * sky_energy);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// Writing alpha moves the dome behind the opaque pass, so hidden sky pixels cost nothing.
	ALPHA = 1.0;
#else
	// Drawn among the blended passes, where the frame holds what the web's does.
	ALBEDO = frame_show(ALBEDO);
#endif
}
