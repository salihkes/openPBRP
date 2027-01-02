// Keeps the eyes on the hypercube's leading face as its cells turn through one another.
shader_type spatial;
render_mode unshaded, depth_prepass_alpha;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform sampler2D eye_texture : source_color;
#else
// Read as stored, as the web filters it; the shader decodes what it reads.
uniform sampler2D eye_texture;
#endif
#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"
uniform float angle = 0.0;
uniform float lift = 0.065;
uniform float projection_distance = 2.7037037;
uniform float projection_scale = 3.4074074;

float projected_z(float z, float w, float c, float s) {
	float d = projection_distance - z * s - w * c;
	return (z * c - w * s) * projection_scale / d;
}

void vertex() {
	float c = cos(angle);
	float s = sin(angle);
	float front_z = 0.0;
	for (int zi = 0; zi < 2; zi++) {
		for (int wi = 0; wi < 2; wi++) {
			float z = float(zi) * 2.0 - 1.0;
			float w = float(wi) * 2.0 - 1.0;
			front_z = min(front_z, projected_z(z, w, c, s));
		}
	}
	VERTEX.z = sign(VERTEX.z) * (lift - front_z);
}

void fragment() {
	vec4 art = texture(eye_texture, UV);
	ALBEDO = art.rgb;
	ALPHA = art.a;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Shown, fogged and blended as the web's encoded frame does it.
	ALBEDO = frame_show_fogged(display_decode(ALBEDO), VERTEX, mat3(INV_VIEW_MATRIX));
#endif
}
