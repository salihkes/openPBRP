// The view down from altitude at medium and high quality: marched clouds over the ground.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never,
	cull_disabled, fog_disabled, shadows_disabled;

#include "res://src/sky/aerial.gdshaderinc"
