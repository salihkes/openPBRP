// Drawn before every blended pass: turns the frame left by the opaque scene into the web's.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled,
	shadows_disabled;

#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"

#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D drawn : hint_screen_texture, repeat_disable, filter_nearest;
#endif

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// From here on the frame holds what the web's holds, and plain blending lands where its does.
	ALBEDO = frame_show(textureLod(drawn, SCREEN_UV, 0.0).rgb);
#endif
}
