// The glow around a star: a quad that always faces the camera, twelve star radii wide.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, depth_draw_never;

uniform vec3 tint : source_color = vec3(1.0, 0.94, 0.8);
uniform float opacity = 1.0;

void vertex() {
	float radius = length(MODELVIEW_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * vec4(MODELVIEW_MATRIX[3].xyz + VERTEX * radius, 1.0);
}

void fragment() {
	vec2 q = (UV - 0.5) * 12.0;
	float r = length(q);
	float edge = max(0.0, r - 1.0);
	float angle = atan(q.y, q.x + 0.00001);
	float plume = 0.8 + 0.08 * sin(8.0 * angle) + 0.12 * sin(21.0 * angle + 0.5 * cos(angle * 5.0));
	float fire = 0.54 * exp(-6.0 * edge) + 0.21 * exp(-1.55 * edge) * plume;
	float halo = 0.075 * exp(-0.66 * edge);
	ALBEDO = tint;
	ALPHA = opacity * (fire + halo) * (1.0 - smoothstep(4.5, 6.0, r));
}
