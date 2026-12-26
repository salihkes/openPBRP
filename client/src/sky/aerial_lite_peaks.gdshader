// The view down on a map with mountains at low quality: the clouds as one lit sheet.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never,
	cull_disabled, fog_disabled, shadows_disabled;

#define CLOUD_LITE
#define TALL_PEAKS
#include "res://src/sky/aerial.gdshaderinc"
