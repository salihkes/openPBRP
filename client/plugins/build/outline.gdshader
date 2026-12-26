// Draws only the edges of a box's faces, a fixed number of pixels wide, in the instance's colour.
shader_type spatial;
render_mode unshaded, cull_back, skip_vertex_transform, shadows_disabled;

// How far the outline is pulled toward the eye, as a share of its distance, so it never
// fights the faces of the part it surrounds.
const float PULL = 0.004;

varying float width;

void vertex() {
	width = INSTANCE_CUSTOM.x;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * (1.0 - PULL);
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 inward = min(UV, 1.0 - UV) / max(fwidth(UV), vec2(0.000001));
	if (min(inward.x, inward.y) > width) {
		discard;
	}
	ALBEDO = COLOR.rgb;
}
