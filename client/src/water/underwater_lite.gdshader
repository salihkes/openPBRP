// The underwater veil for low quality and headsets: no depth texture, a fixed reach instead.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never,
	depth_test_disabled, fog_disabled, shadows_disabled;

#include "res://src/water/underwater.gdshaderinc"
