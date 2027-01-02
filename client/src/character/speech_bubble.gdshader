// A white speech balloon with an ink rim and a tail, always turned to face the viewer.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"

uniform vec2 panel_size = vec2(1.0, 0.5);
uniform float corner = 0.056;
uniform float rim = 0.007;
uniform float tail = 0.063;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform vec4 fill : source_color = vec4(1.0);
uniform vec4 ink : source_color = vec4(0.141, 0.216, 0.278, 1.0);
#else
// As given, display-encoded, as the web's shader has them; the shader decodes their mix.
uniform vec4 fill = vec4(1.0);
uniform vec4 ink = vec4(0.141, 0.216, 0.278, 1.0);
#endif
uniform float fade = 1.0;

void vertex() {
	vec2 scale = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX[3] + vec4(VERTEX.xy * scale, 0.0, 0.0));
}

void fragment() {
	vec2 point = (UV - 0.5) * panel_size;
	vec2 half_size = panel_size * 0.5;
	vec2 q = abs(point + vec2(0.0, tail * 0.5)) - (half_size - vec2(0.0, tail * 0.5)) + corner;
	float box = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner;
	float spike = (abs(point.x) * 1.3 + point.y - half_size.y) * 0.61;
	float edge = min(box, max(spike, -point.y));
	float soft = max(fwidth(edge), 0.0005);
	float inside = 1.0 - smoothstep(-soft, soft, edge);
	float rimmed = smoothstep(-rim - soft, -rim + soft, edge);
	ALBEDO = mix(fill.rgb, ink.rgb, rimmed);
	ALPHA = inside * fade;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Shown, fogged and blended as the web's encoded frame does it.
	ALBEDO = frame_show_fogged(display_decode(ALBEDO), VERTEX, mat3(INV_VIEW_MATRIX));
#endif
}
