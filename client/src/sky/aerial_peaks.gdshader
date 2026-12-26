// The view down on a map with mountains at medium and high quality: marched clouds.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never,
	cull_disabled, fog_disabled, shadows_disabled;

#define TALL_PEAKS
#include "res://src/sky/aerial.gdshaderinc"
