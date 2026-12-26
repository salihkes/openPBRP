// The surface of a star: limb darkening and fine granules.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.94, 0.8);
varying vec3 local;

void vertex() {
	local = NORMAL;
}

void fragment() {
	vec3 n = normalize(local);
	float limb = max(dot(VIEW, normalize(NORMAL)), 0.0);
	float granules = sin(n.y * 76.0 + sin(n.x * 54.0)) * sin(n.z * 84.0 + n.x * 50.0);
	granules *= 1.0 - smoothstep(0.01, 0.065, length(fwidth(n)));
	vec3 heat = mix(tint, vec3(1.0, 0.94, 0.83), 0.55 * sqrt(limb));
	ALBEDO = heat * (0.9 + 1.08 * limb + 0.13 * granules);
}
