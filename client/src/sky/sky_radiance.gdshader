// A plain gradient the engine turns into reflections; the visible sky is drawn by the dome.
shader_type sky;

#include "res://src/sky/display.gdshaderinc"

// Both directions are given in the scene's axes, as EYEDIR is.
uniform vec3 up = vec3(0.0, 1.0, 0.0);
uniform vec3 zenith = vec3(0.10, 0.22, 0.50);
uniform vec3 horizon = vec3(0.45, 0.55, 0.68);
uniform vec3 ground = vec3(0.045, 0.052, 0.062);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_glow = vec3(0.0);

void sky() {
	float height = dot(EYEDIR, up);
	vec3 color = height > 0.0 ? mix(horizon, zenith, sqrt(height))
		: mix(horizon, ground, smoothstep(0.0, 0.18, -height));
	float toward_sun = max(dot(EYEDIR, sun_direction), 0.0);
	// The colours given are display-encoded, as the Compatibility renderer takes a sky's.
	COLOR = from_display(color + sun_glow * pow(toward_sun, 48.0) * step(0.0, height));
}
