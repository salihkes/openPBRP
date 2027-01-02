// Rings where raindrops strike standing water on a near-level surface, as a tilt of its normal.

const float RING_CELLS_PER_METRE = 2.37;

float ring_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Slope of one ring's height along the two screen directions. One strike per cell and cycle.
vec2 ring_slope(vec2 cells, vec2 cells_dx, vec2 cells_dy, float time, float rain) {
	float footprint = max(length(cells_dx), length(cells_dy));
	if (footprint > 0.33) { return vec2(0.0); }
	vec2 tile = floor(cells);
	float seed = ring_hash(vec3(tile, 0.72));
	float phase = time * (0.90 + 0.65 * seed) + seed;
	float age = fract(phase);
	float strike = ring_hash(vec3(tile, floor(phase) + 0.37));
	float chance = ring_hash(vec3(tile, floor(phase) + 7.63));
	float amount = smoothstep(chance - 0.065, chance + 0.065, rain * (1.54 - 0.44 * rain));
	vec2 delta = fract(cells) - (0.30 + 0.40 * fract(strike * vec2(37.0, 71.0)));
	float r = length(delta);
	float width = 0.034 + 0.018 * age;
	float wave = (r - age * mix(0.235, 0.29, strike)) / width;
	float envelope = sin(PI * age) * (1.30 - 0.65 * age) * amount;
	float slope = -0.030 * exp(-wave * wave) * envelope
		* (3.5 * sin(3.5 * wave) + 2.0 * wave * cos(3.5 * wave));
	vec2 tilt = slope * delta / max(r, 0.0001);
	return vec2(dot(tilt, cells_dx), dot(tilt, cells_dy))
		* (1.0 - smoothstep(width, width * 3.0, footprint));
}

// The two axes of the planet's frame that lie flattest against a surface facing up.
vec2 ring_plane(vec3 p, vec3 up) {
	vec3 a = abs(up);
	return a.x > a.y && a.x > a.z ? p.zy : (a.y > a.z ? p.xz : p.xy);
}

// The view-space normal tilted by rings. planet_position and up are in the planet's frame,
// view_position is in metres; water and rain are 0 to 1.
vec3 rain_ring_normal(vec3 planet_position, vec3 view_position, vec3 up, vec3 normal,
		float water, float rain, float time) {
	float strength = water * sqrt(rain);
	if (strength < 0.003) { return normal; }
	vec2 cells = ring_plane(planet_position, up) * RING_CELLS_PER_METRE;
	vec2 slope = ring_slope(cells, dFdx(cells), dFdy(cells), time, rain);
	vec3 dx = dFdx(view_position);
	vec3 dy = dFdy(view_position);
	vec3 tx = cross(dy, normal);
	vec3 ty = cross(normal, dx);
	float det = dot(dx, tx);
	vec3 gradient = (slope.x * tx + slope.y * ty) * sign(det) / max(abs(det), 0.000001);
	return normalize(normal - gradient * strength);
}
