// Colour handoff to the Compatibility renderer: linear light to what ALBEDO and EMISSION must hold.

// The renderer takes ALBEDO and EMISSION as display-encoded colour and decodes them like this.
vec3 display_decode(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 display_decode_slope(vec3 c) {
	return c * (c * 0.915918033 + 1.364342222) + 0.012522878;
}

// Linear light to the value ALBEDO or EMISSION must hold for the renderer to recover it.
vec3 to_display(vec3 linear) {
	vec3 x = max(linear, vec3(0.0));
	vec3 c = (sqrt(0.000156822 + 2.728684444 * x) - 0.012522878) / 1.364342222;
	c -= (display_decode(c) - x) / display_decode_slope(c);
	c -= (display_decode(c) - x) / display_decode_slope(c);
	return c;
}

// A screen texture sample back to linear scene light. The frame holds exposed, sRGB-encoded colour.
vec3 frame_to_light(vec3 c, float exposure) {
	vec3 low = c / 12.92;
	vec3 high = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(high, low, lessThan(c, vec3(0.04045))) / max(exposure, 0.001);
}
