// A planet or moon drawn without textures: tint, soft markings, cloud bands, day and night.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform vec3 tint : source_color = vec3(0.6);
uniform vec3 haze : source_color = vec3(0.0);
uniform bool banded = false;
uniform float seed = 0.0;
// Unit vector from the body to its star, in world axes.
uniform vec3 sun = vec3(1.0, 0.0, 0.0);
varying vec3 local;
varying vec3 outward;

void vertex() {
	local = NORMAL;
	outward = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(local);
	float incidence = dot(normalize(outward), sun);
	float rim = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float markings = 0.85 + 0.18 * sin(n.x * 9.0 + seed) * cos(n.y * 7.0 - seed * 0.7)
			* sin(n.z * 8.0 + seed * 1.3);
	vec3 land = tint * markings;
	if (banded) {
		float h = n.y + 0.012 * sin(10.0 * n.x + seed);
		float bands = sin(24.0 * h + seed) + 0.36 * cos(57.0 * h);
		land = tint * (0.98 + 0.21 * bands);
	}
	vec3 pigment = land * (0.07 + 1.15 * sqrt(max(0.0, incidence)));
	float scattering = 0.075 + 0.55 * smoothstep(-0.6, 0.5, incidence);
	pigment += (haze + 0.04) * scattering * pow(rim, 2.6);
	ALBEDO = pigment;
}
