// Draws an icon in one chosen colour, taking only its shape from the texture.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	COLOR = vec4(tint.rgb, tint.a * texture(TEXTURE, UV).a);
}
