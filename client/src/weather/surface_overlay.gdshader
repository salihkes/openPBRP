// Snow, wet film, pools and rain rings over placed things, for medium and high quality.
shader_type spatial;
render_mode blend_premul_alpha, fog_disabled, depth_draw_never, diffuse_burley,
	specular_schlick_ggx;

#include "res://src/weather/surface_overlay.gdshaderinc"
