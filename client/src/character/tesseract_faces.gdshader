// One cubic cell of the turning hypercube, drawn as see-through flag panels.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "flag_art.gdshaderinc"

uniform float angle = 0.0;
uniform float cell_w = 1.0;
uniform float opacity = 0.5;
uniform float projection_distance = 2.7037037;
uniform float projection_scale = 3.4074074;

void vertex() {
	vec3 p = VERTEX / 2.0;
	float c = cos(angle);
	float s = sin(angle);
	float z = p.z * c - cell_w * s;
	float w = p.z * s + cell_w * c;
	VERTEX = vec3(p.x, p.y, z) * projection_scale / (projection_distance - w);
}

void fragment() {
	vec4 art = flag_art(UV);
	ALBEDO = art.rgb;
	ALPHA = opacity;
}
