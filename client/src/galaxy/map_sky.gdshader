// The backdrop: faint uncatalogued stars, thickening into the Milky Way on the galactic plane.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_front, depth_draw_never;

// Rotation from map axes to galactic axes (x to the centre, z to the north pole).
uniform mat3 galactic = mat3(1.0);
uniform float opacity = 1.0;
varying vec3 ray;

void vertex() {
	ray = VERTEX;
}

// Sparse points on a 3D grid over the unit sphere: no pole seam, fixed to the sky.
float background(vec3 dir, float scale) {
	vec3 pos = scale * dir;
	vec3 cell = floor(pos);
	vec3 rnd = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	rnd += dot(rnd, rnd.yxz + 33.33);
	rnd = fract((rnd.xxy + rnd.yxx) * rnd.zyx);
	vec3 d = fract(pos) - 0.25 - 0.5 * rnd;
	return smoothstep(0.86, 0.99, rnd.z) * exp(-dot(d, d) * 92.0);
}

void fragment() {
	vec3 dir = normalize(ray);
	vec3 g = galactic * dir;
	float plane = exp(-g.z * g.z * 26.0);
	float toward_centre = 0.55 + 0.45 * g.x;
	float band = plane * toward_centre;
	float light = background(dir, 112.0) * 0.2 + background(dir, 203.0) * 0.09;
	light += band * (background(dir, 310.0) * 0.5 + background(dir, 480.0) * 0.35);
	vec3 glow = vec3(0.07, 0.078, 0.11) * band;
	// A little noise hides the steps of so dark a gradient.
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	glow *= 0.9 + 0.2 * grain;
	ALBEDO = (vec3(0.0012, 0.0018, 0.0047) + glow + vec3(0.74, 0.84, 1.0) * light) * opacity;
}
