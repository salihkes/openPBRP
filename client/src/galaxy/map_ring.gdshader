// A planet's rings: dust lanes, one gap, and the planet's own shadow across them.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;

uniform vec3 tint : source_color = vec3(0.9, 0.8, 0.6);
// Ring edges and the gap, in planet radii.
uniform float inner = 1.24;
uniform float outer = 2.27;
uniform vec2 gap = vec2(1.95, 2.03);
// Unit vector from the planet to its star, in the planet's own axes.
uniform vec3 sun = vec3(1.0, 0.0, 0.0);
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float radius = length(local);
	float u = (radius - inner) / (outer - inner);
	float open = 1.0 - smoothstep(gap.x - 0.01, gap.x + 0.01, radius)
			* (1.0 - smoothstep(gap.y - 0.01, gap.y + 0.01, radius));
	float dust = 0.56 + 0.27 * sin(u * 46.0) + 0.17 * cos(u * 118.0);
	float edge = smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.89, 1.0, u));
	float along = dot(local, sun);
	float off_axis = length(local - along * sun);
	float lit = along > 0.0 ? 1.0 : smoothstep(0.96, 1.04, off_axis);
	ALBEDO = (tint * vec3(0.96, 0.89, 0.82) + vec3(0.14, 0.11, 0.08)) * (0.55 + 0.66 * dust)
			* mix(0.12, 1.0, lit);
	ALPHA = open * edge * (0.55 + 0.4 * dust);
}
