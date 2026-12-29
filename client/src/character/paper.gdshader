// Two original, independently drawn sides. The left panel faces local -Z.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	// The face seen from behind has its horizontal axis reversed in object space.
	float u = FRONT_FACING ? UV.x * 0.5 : 1.0 - UV.x * 0.5;
	vec4 ink = texture(sheet, vec2(u, UV.y));
	ALBEDO = ink.rgb;
	ROUGHNESS = 1.0;
	ALPHA = ink.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
