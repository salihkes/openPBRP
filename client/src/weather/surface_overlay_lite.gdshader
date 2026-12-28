// Snow and a darkening wet film over placed things, for low quality and headsets.
shader_type spatial;
render_mode blend_premul_alpha, fog_disabled, depth_draw_never, diffuse_lambert, specular_disabled;

#define OVERLAY_LITE
#include "res://src/weather/surface_overlay.gdshaderinc"
