// Air and clouds between a high observer and the ground, laid over the planet as one screen pass.

#include "res://src/sky/air.gdshaderinc"
#include "res://src/sky/display.gdshaderinc"
#include "res://src/sky/place.gdshaderinc"
#include "res://src/sky/web_frame.gdshaderinc"

// Position of the observer in planet radii.
uniform vec3 observer = vec3(0.0, 2.0, 0.0);
uniform float coverage = 1.0;
uniform float sky_energy = 1.0;
#if defined(TALL_PEAKS) && !defined(CLOUD_LITE)
uniform float planet_radius = 637.494;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#endif

varying vec3 ray;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
	// In a headset the projection belongs to one eye while the view is the head's: the ray
	// starts at that eye, not at the head.
	vec4 target = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 1.0, 1.0);
	ray = turn_to_planet(mat3(INV_VIEW_MATRIX) * (target.xyz / target.w - EYE_OFFSET));
}

void fragment() {
	vec3 d = normalize(ray);
	float reach = 0.0;
#if defined(TALL_PEAKS) && !defined(CLOUD_LITE)
	// Each column of air ends at the actual slope: a mountain can stand well past the
	// horizon of the sea.
	float z = texture(scene_depth, SCREEN_UV).x;
	if (z <= 0.0) { discard; }
	vec4 hit = INV_PROJECTION_MATRIX
		* vec4(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, z), 1.0);
	reach = length(hit.xyz / max(hit.w, 1e-6) - EYE_OFFSET) / (planet_radius * planet_unit);
#else
	// The ground is the planet's sphere, so no depth texture is read.
	vec2 ground = sphere_interval(observer, d, 1.0);
	if (ground.y <= 0.0 || ground.x <= 0.0) { discard; }
	reach = ground.x;
#endif
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 light;
	vec3 trans;
	atmosphere(observer, d, reach, 0.32 + 0.36 * grain, light, trans);
	float opacity = clamp(1.0 - dot(trans, LUMA), 0.0, 1.0);
#ifdef TALL_PEAKS
	// Premultiply after encoding for the Compatibility renderer.
	ALBEDO = to_display(light * sky_energy / max(opacity, 0.002)) * opacity * coverage;
#else
	ALBEDO = to_display(light * coverage * sky_energy);
#endif
	ALPHA = opacity * coverage;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// The web lays this colour over its encoded frame; the same is worked out against the scene.
	vec3 laid = ALBEDO;
#ifdef TALL_PEAKS
	laid = display_decode(display_encode(light * sky_energy / max(opacity, 0.002)) * ALPHA);
#endif
	ALBEDO = frame_show(laid);
#endif
}
