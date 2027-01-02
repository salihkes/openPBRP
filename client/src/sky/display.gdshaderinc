// Colour handoff to the renderer: linear light to what ALBEDO and EMISSION must hold.

// The Compatibility renderer takes ALBEDO and EMISSION as display-encoded colour and decodes them
// like this. Textures drawn for it are decoded the same way under every renderer.
vec3 display_decode(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 display_decode_slope(vec3 c) {
	return c * (c * 0.915918033 + 1.364342222) + 0.012522878;
}

// Linear light to the encoded colour that display_decode turns back into it.
vec3 display_encode(vec3 linear) {
	vec3 x = max(linear, vec3(0.0));
	vec3 c = (sqrt(0.000156822 + 2.728684444 * x) - 0.012522878) / 1.364342222;
	c -= (display_decode(c) - x) / display_decode_slope(c);
	c -= (display_decode(c) - x) / display_decode_slope(c);
	return c;
}

// Linear light to the value ALBEDO or EMISSION must hold for the renderer to recover it. Only
// the Compatibility renderer decodes them; the others take linear light as it is.
vec3 to_display(vec3 linear) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return display_encode(linear);
#else
	return max(linear, vec3(0.0));
#endif
}

// A display-encoded colour to the value ALBEDO or EMISSION must hold to show it.
vec3 from_display(vec3 encoded) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return encoded;
#else
	return display_decode(encoded);
#endif
}

// A screen texture sample back to linear scene light. The Compatibility renderer's frame holds
// exposed, sRGB-encoded colour; the others keep linear light until the whole frame is finished.
vec3 frame_to_light(vec3 c, float exposure) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 low = c / 12.92;
	vec3 high = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(high, low, lessThan(c, vec3(0.04045))) / max(exposure, 0.001);
#else
	return c;
#endif
}
