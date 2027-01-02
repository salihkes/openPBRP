// What lies beyond the air: procedural stars, the Milky Way band, the sun's disc and other bodies.

const int MAX_BODIES = 8;
const float STARS_DROWNED = 0.25;

// Takes celestial directions into the planet's frame.
uniform mat3 star_basis = mat3(1.0);
uniform vec3 galactic_pole = vec3(-0.198, 0.456, -0.868);
uniform float star_density = 0.85;
// The star's angular radius over that of the Sun seen from Earth, for which the disc was drawn.
uniform float sun_size = 1.0;
// Angle one pixel covers, in radians: bodies smaller than this are drawn as points.
uniform float pixel_angle = 0.0015;
uniform int body_count = 0;
// xyz direction to the body in the planet's frame, w angular radius in radians.
uniform vec4 body_places[8];
// rgb colour, w brightness of a body too small to resolve.
uniform vec4 body_colors[8];
// Unit vector from each body toward the sun.
uniform vec3 body_sun_sides[8];

uint star_pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}

float star_hash(vec3 p) {
	uint x = floatBitsToUint(p.x);
	uint y = floatBitsToUint(p.y);
	uint z = floatBitsToUint(p.z);
	return float(star_pcg(x ^ star_pcg(y ^ star_pcg(z)))) / 4294967295.0;
}

float star_dust(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 k = vec2(0.0, 1.0);
	return mix(
		mix(mix(star_hash(i), star_hash(i + k.yxx), f.x),
			mix(star_hash(i + k.xyx), star_hash(i + k.yyx), f.x), f.y),
		mix(mix(star_hash(i + k.xxy), star_hash(i + k.yxy), f.x),
			mix(star_hash(i + k.xyy), star_hash(i + k.yyy), f.x), f.y), f.z);
}

// A dense faint field and a sparse layer of bright stars, fixed to the celestial frame.
vec3 star_field(vec3 d) {
	vec3 color = vec3(0.0);
	float wanted = pixel_angle * 380.0 * 1.3;
	float reach = clamp(wanted, 0.30, 0.48);
	// A star smaller than a pixel keeps its light instead of fading out.
	float boost = clamp(wanted * wanted / (reach * reach), 1.0, 4.0);
	for (int k = 0; k < 2; k++) {
		vec3 grid = d * (k == 0 ? 380.0 : 155.0);
		vec3 cell = floor(grid);
		float h = star_hash(cell + float(k) * 91.0);
		float threshold = k == 0 ? 1.0 - 0.0028 * star_density : 1.0 - 0.0010 * star_density;
		if (h > threshold) {
			float b = star_hash(cell + vec3(17.0));
			vec3 tint = mix(vec3(1.0, 0.82, 0.62), vec3(0.74, 0.86, 1.0), b);
			float spot = 1.0 - smoothstep(0.0, reach, length(fract(grid) - 0.5));
			color += tint * spot * (k == 0 ? 0.55 : 2.15) * (0.45 + b);
		}
	}
	return color * boost;
}

vec3 milky_way(vec3 d) {
	float lat = dot(d, galactic_pole);
	// HEAVENS_LITE, defined before this file, swaps the noise band for a cheap one.
#ifdef HEAVENS_LITE
	float band = exp(-lat * lat * 16.0);
	float clump = 0.55 + 0.45 * sin(d.x * 23.0 + sin(d.y * 17.0) * 2.0)
		* sin(d.z * 19.0 + sin(d.x * 13.0) * 2.0);
	return vec3(0.22, 0.27, 0.44) * band * 0.0045 * clump;
#else
	if (abs(lat) >= 0.53) { return vec3(0.0); }
	float v = star_dust(d * 12.0) * 0.6 + star_dust(d * 32.0) * 0.24 + star_dust(d * 66.0) * 0.16;
	float lane = lat + (v - 0.5) * 0.23;
	float clouds = exp(-lane * lane * 42.0) * (0.006 + pow(v, 3.0) * 0.09);
	clouds *= 1.0 - 0.82 * exp(-lane * lane * 780.0);
	return mix(vec3(0.39, 0.57, 1.0), vec3(1.0, 0.64, 0.45), v * v) * clouds;
#endif
}

// Adds each body's lit disc, or a point of light when it is too small to resolve,
// and reports how much of the ray the discs cover.
vec3 bodies(vec3 d, out float cover) {
	vec3 color = vec3(0.0);
	cover = 0.0;
	for (int i = 0; i < MAX_BODIES; i++) {
		if (i >= body_count) { break; }
		vec3 toward = body_places[i].xyz;
		float radius = body_places[i].w;
		vec3 across = d - toward * dot(d, toward);
		float offset = length(across);
		if (dot(d, toward) < 0.0 || offset > max(radius, pixel_angle) * 4.0) { continue; }
		if (radius < pixel_angle * 1.5) {
			float spread = offset / (pixel_angle * 1.3);
			color += body_colors[i].rgb * body_colors[i].w * exp(-spread * spread);
			continue;
		}
		vec2 rim = vec2(radius - pixel_angle, radius + pixel_angle);
		float disc = 1.0 - smoothstep(rim.x, rim.y, offset);
		vec3 s = across / radius;
		vec3 normal = s - toward * sqrt(max(0.0, 1.0 - dot(s, s)));
		float lit = smoothstep(-0.08, 0.14, dot(normalize(normal), body_sun_sides[i]));
		color += body_colors[i].rgb * (0.012 + 0.988 * lit) * disc;
		cover = max(cover, disc);
	}
	return color;
}

// Everything behind the air along direction d of the planet's frame, seen from obs (planet radii).
// sun_direction, sun_tint and LUMA come from air.gdshaderinc, which is included first.
vec3 heavens(vec3 d, vec3 obs, float in_air, float sun_height, vec3 sky_glow) {
	vec3 col = vec3(0.00028, 0.00048, 0.00105);
	// Stars drown as daylight or twilight fills the sky; by day they are not worked out at all.
	float brightness = dot(sky_glow, LUMA);
	if (brightness < STARS_DROWNED) {
		vec3 celestial = normalize(transpose(star_basis) * d);
		col += star_field(celestial) + milky_way(celestial);
		col *= exp(-brightness * 85.0 / (0.22 + max(col.r, max(col.g, col.b))));
		col *= 1.0 - in_air * smoothstep(-0.18, -0.02, sun_height);
	}

	float body_cover;
	vec3 body_light = bodies(d, body_cover);
	col = col * (1.0 - body_cover) + body_light;

	// The solar disc, lifted by refraction near the horizon, and its low-sun aureole.
	vec3 sun = sun_direction;
	vec3 up = obs / max(length(obs), 0.001);
	float bend = in_air * 0.0095 * (1.0 - smoothstep(0.0, 0.14, sun_height));
	vec3 refracted_sun = normalize(sun + bend * up);
	float chord = length(d - refracted_sun);
	float disc = 1.0 - smoothstep(0.0044, 0.0058, chord / sun_size);
	float air_mass = 1.0 / (max(sun_height, 0.0) + 0.035);
	vec3 beam = exp(-vec3(0.060, 0.132, 0.265) * air_mass * in_air);
	float optical_radius = 1.0 + max(length(obs) - 1.0, 0.0) * OPTICAL_HEIGHT_SCALE;
	float dip = sqrt(max(0.0, 1.0 - 1.0 / (optical_radius * optical_radius)));
	float above_limb = mix(1.0, smoothstep(-0.001, 0.001, dot(up, d) + dip), in_air);
	col += vec3(1.0, 0.96, 0.90) * beam * 28.0 * disc * above_limb * (1.0 - body_cover) * sun_tint;
	// Outside the air the sun keeps a corona instead of an aureole.
	float corona = 0.65 / (1.0 + pow(chord / 0.015, 2.2));
	col += vec3(1.0, 0.96, 0.88) * corona * 1.6 * (1.0 - in_air) * (1.0 - body_cover) * sun_tint;

	// A bright inner aureole and a broad warm shoulder, visible before the disc rises.
	float clearance = sun_height + bend + dip;
	vec3 offset = d - refracted_sun + up * min(clearance, 0.0);
	float halo = 1.40 * smoothstep(-0.012, 0.018, clearance) / (1.0 + chord * chord * 520.0)
		+ 0.82 * smoothstep(-0.080, 0.018, clearance) / (1.0 + dot(offset, offset) * 24.0);
	vec3 tint = mix(
		vec3(1.0, 0.32, 0.055), vec3(1.0, 0.81, 0.52), smoothstep(-0.04, 0.16, sun_height));
	float low_sun = 1.0 - smoothstep(0.04, 0.34, sun_height);
	col += tint * halo * low_sun * in_air;
	return col;
}
