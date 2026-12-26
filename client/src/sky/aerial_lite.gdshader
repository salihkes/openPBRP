// The view down from altitude at low quality: the cloud deck as one lit sheet over the ground.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never,
	cull_disabled, fog_disabled, shadows_disabled;

#define CLOUD_LITE
#include "res://src/sky/aerial.gdshaderinc"
