// Reads a flag image in either layout: the two-panel atlas as drawn, a plain flag over each panel.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform sampler2D flag : source_color, filter_linear_mipmap, repeat_disable;
#else
// Read as stored, as the web filters it; the shader decodes what it reads.
uniform sampler2D flag : filter_linear_mipmap, repeat_disable;
#endif
uniform bool plain = false;
uniform vec4 front_panel = vec4(0.578, 0.312, 0.996, 0.671);
uniform vec4 back_panel = vec4(0.004, 0.312, 0.422, 0.671);

// A plain flag reads the right way round on the front and mirrored on the back, like cloth
// seen from behind. Past a panel's edge its outermost colour carries on.
vec4 flag_art(vec2 uv) {
	if (!plain) {
		return texture(flag, uv);
	}
	bool front = uv.x > 0.5 * (back_panel.z + front_panel.x);
	vec4 panel = front ? front_panel : back_panel;
	vec2 span = panel.zw - panel.xy;
	vec2 at = (uv - panel.xy) / span;
	at.x = front ? at.x : 1.0 - at.x;
	return textureGrad(flag, clamp(at, 0.0, 1.0), dFdx(uv) / span, dFdy(uv) / span);
}
