// Shared by the sky dome shaders: the dome's place at the far plane and the floor below the limb.

#include "res://src/sky/place.gdshaderinc"

// Position of the observer in planet radii.
uniform vec3 observer = vec3(0.0, 1.003, 0.0);
uniform float sky_energy = 1.0;

const float FAR_NUDGE = 1e-6;

// Clip position of a direction of the planet's frame, just inside the far plane. A zero w drops
// each eye's offset, so both eyes of a headset see the dome at infinity.
vec4 dome_position(vec3 direction, mat4 view, mat4 projection) {
	vec4 clip = projection * vec4(mat3(view) * turn_to_world(direction), 0.0);
	return vec4(clip.xy, mix(CLIP_SPACE_FAR, 1.0, FAR_NUDGE) * clip.w, clip.w);
}

// sphere_interval and the cloud heights come from air.gdshaderinc, which is included first.
bool below_limb(vec3 d) {
	vec2 ground = sphere_interval(observer, d, 1.0);
	return dot(observer, observer) >= 1.0 ? ground.y > 0.0 : dot(observer, d) < 0.0;
}

vec3 floor_color(float sun_height) {
	return mix(vec3(0.0042, 0.0064, 0.0085), vec3(0.045, 0.052, 0.062),
		smoothstep(-0.08, 0.25, sun_height));
}

// How much of the air's own glow belongs to an observer at this distance from the centre.
float air_presence(float distance) {
	return 1.0 - smoothstep(cloud_base, 2.0 * air_top - cloud_base, distance);
}

float upper_air(float distance) {
	return 0.72 * (1.0 - smoothstep(cloud_base, air_top, distance));
}
