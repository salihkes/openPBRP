// Modelled rock round a tunnel, painted like the ground beside it.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#define IS_VOLUME
#include "res://src/planet/terrain.gdshaderinc"
