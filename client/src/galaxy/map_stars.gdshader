// Catalogue stars as points of a steady size on screen, each at its real place in light-years.
shader_type spatial;
render_mode skip_vertex_transform, unshaded, fog_disabled, blend_add, depth_draw_never,
		cull_disabled;

// The view centre, as the star it belongs to plus a small offset, in light-years. Kept
// apart so that star stays exactly put when the view is deep inside its system.
uniform vec3 focus_star = vec3(0.0);
uniform vec3 focus_offset = vec3(0.0);
uniform float units_per_light_year = 1.0;
uniform float sky_radius = 3000.0;
uniform float opacity = 1.0;
uniform vec2 point_size = vec2(3.0, 11.0);
varying float flux;

void vertex() {
	vec3 place = ((MODEL_MATRIX[3].xyz - focus_star) - focus_offset) * units_per_light_year;
	float range = length(place);
	// Stars too far for the view are pulled onto the sky.
	if (range > sky_radius) {
		place *= sky_radius / range;
	}
	vec3 center = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	float pixel = max(0.00001, -center.z) * 2.0 / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	VERTEX = center + vec3(VERTEX.xy * pixel * mix(point_size.x, point_size.y, COLOR.a), 0.0);
	flux = opacity * (0.4 + 0.6 * COLOR.a);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	float light = exp(-r2 * 14.0) + 0.062 * exp(-r2 * 4.0);
	ALBEDO = COLOR.rgb;
	ALPHA = light * flux;
}
