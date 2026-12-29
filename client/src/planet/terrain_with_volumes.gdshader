// The ground of a map with tunnels: it is open where modelled rock takes its place.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#define HAS_VOLUMES
#include "res://src/planet/terrain.gdshaderinc"
