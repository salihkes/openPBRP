// The underwater veil for medium and high quality, measured against the depth of the scene.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never,
	depth_test_disabled, fog_disabled, shadows_disabled;

#define VEIL_READS_DEPTH
#include "res://src/water/underwater.gdshaderinc"
