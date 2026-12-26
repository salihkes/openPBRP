// The backdrop behind sign-in and loading: stepped blue rings with slightly uneven edges.
shader_type canvas_item;
render_mode unshaded;

uniform vec4 center_blue : source_color = vec4(0.16, 0.54, 0.80, 1.0);
uniform vec4 edge_blue : source_color = vec4(0.105, 0.32, 0.57, 1.0);
uniform vec2 center = vec2(0.5, 0.43);

void fragment() {
	vec2 position = (UV - center) * vec2(1.42, 1.0);
	float angle = atan(position.y, position.x);
	float radius = length(position);
	radius += (sin(angle * 3.0 + 0.7) + sin(angle * 5.0)) * 0.003;
	float band = floor(clamp(radius / 0.85, 0.0, 1.0) * 11.0) / 11.0;
	COLOR = mix(center_blue, edge_blue, band);
}
