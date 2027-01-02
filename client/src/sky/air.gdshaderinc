// The planet's air and clouds as one volume, in the planet's frame and in planet radii.

uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
// The star's colour over that of the Sun, for which every colour here was chosen.
uniform vec3 sun_tint = vec3(1.0);
uniform float cloud_phase = 0.0;
uniform float air_top = 1.56;
uniform float cloud_base = 1.285;
uniform float cloud_top = 1.38;
uniform vec3 molecular_scattering = vec3(0.34, 0.75, 1.52);
uniform float aerosol_extinction = 0.12;
uniform float cover_bias = 0.0;
// Lightning inside the deck: xyz in planet radii, w brightness.
uniform vec4 flash = vec4(0.0);
// Longitude-latitude chart of cover, condensed water, precipitation and storm strength.
uniform sampler2D weather_field : filter_linear, repeat_enable;
uniform sampler3D cloud_shape : repeat_enable, filter_linear;
uniform sampler3D cloud_erosion : repeat_enable, filter_linear;
uniform int cloud_steps = 14;
uniform int air_steps = 5;
uniform bool fine_light = false;

const vec2 MISS = vec2(2e5, -2e5);
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
// Sunlight treats the drawn deck as a low layer of a far larger planet, so dusk lasts.
const float OPTICAL_HEIGHT_SCALE = 0.0015;
const float AIR_SCALE_HEIGHT = 0.148;
const float DUST_SCALE_HEIGHT = 0.064;
const float LITE_SHEET_LEVEL = 0.24;
const float LITE_SHEET_DEPTH = 0.014;
const int MAX_CLOUD_STEPS = 48;
const int MAX_AIR_STEPS = 10;

float twilight_strength(float sun_height) {
	float fading = exp2(min(0.0, (sun_height + 0.034) * 23.0));
	return fading * smoothstep(-0.309, -0.225, sun_height)
		* (1.0 - smoothstep(0.018, 0.235, sun_height));
}

// Diffuse upper sky behind the cloud deck; the lower air integrates its own scatter.
vec3 twilight_sky(vec3 up, vec3 view_dir, vec3 sun, float sun_height) {
	float height = dot(up, view_dir);
	float altitude = sqrt(height * height + 0.0016);
	float horizon = exp(-altitude * 3.8);
	float night = 1.0 - smoothstep(-0.16, 0.015, sun_height);
	vec3 sky = vec3(0.0025, 0.0055, 0.014) * night * (0.5 + horizon);
	float day = smoothstep(0.018, 0.235, sun_height);
	sky += mix(vec3(0.011, 0.056, 0.147), vec3(0.130, 0.225, 0.340), horizon) * day;
	float strength = twilight_strength(sun_height);
	if (strength <= 0.0) { return sky; }

	float azimuth = dot(view_dir, sun) - height * sun_height;
	float facing = clamp(0.5 + 0.5 * azimuth, 0.0, 1.0);
	float sunward = facing * facing;
	float opposite = (1.0 - facing) * (1.0 - facing);
	float low_sun = smoothstep(-0.13, 0.045, sun_height);
	vec3 blue = mix(vec3(0.010, 0.044, 0.160), vec3(0.085, 0.165, 0.300), horizon);

	float glow = exp(-altitude * mix(13.0, 6.0, low_sun));
	vec3 ember = mix(vec3(0.50, 0.12, 0.022), vec3(1.47, 0.540, 0.078), low_sun);
	vec3 warmth = ember * glow * sunward * sunward;
	warmth += vec3(0.235, 0.077, 0.043) * sunward * horizon;

	// Opposite the sun the planet's shadow climbs into the rose belt as light fades.
	float edge = max(0.0, -sun_height);
	float shadow = 1.0 - smoothstep(edge - 0.065, edge + 0.090, height);
	float band = (height - edge - 0.085) / 0.105;
	blue *= 1.0 - 0.60 * opposite * shadow;
	warmth += vec3(0.14, 0.035, 0.038) * opposite * exp(-band * band);
	return sky + (blue + warmth) * strength;
}

// Compresses the change in vertical for sunlight only; density stays on the drawn globe.
vec3 optical_up(vec3 eye, vec3 radial) {
	float r = length(eye);
	float local = 1.0 - smoothstep(cloud_base, 1.85, r);
	local *= smoothstep(0.0, 0.35, dot(eye, radial));
	return normalize(mix(radial, eye / max(r, 0.001), local * (1.0 - sqrt(OPTICAL_HEIGHT_SCALE))));
}

vec2 sphere_interval(vec3 observer, vec3 direction, float radius) {
	float b = dot(observer, direction);
	vec3 closest = observer - b * direction;
	float h2 = radius * radius - dot(closest, closest);
	if (h2 <= 0.0) { return MISS; }
	float h = sqrt(h2);
	return vec2(-b - h, -b + h);
}

vec2 air_interval(vec3 observer, vec3 direction, float end_distance) {
	vec2 air = sphere_interval(observer, direction, air_top);
	air = vec2(max(0.0, air.x), min(end_distance, air.y));
	vec2 ground = sphere_interval(observer, direction, 1.0);
	if (ground.y > 0.0) {
		if (dot(observer, observer) < 1.0) { air.x = max(air.x, ground.y); }
		else { air.y = min(air.y, max(0.0, ground.x)); }
	}
	return air;
}

vec3 turn_about_pole(vec3 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec3(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
}

// Cloud fraction, condensed water, precipitation, convective activity.
vec4 sample_weather(vec3 up) {
	float rim = 0.5 / float(textureSize(weather_field, 0).y);
	vec2 uv = vec2(atan(up.x, up.z) / TAU + 0.5, acos(clamp(up.y, -1.0, 1.0)) / PI);
	vec4 f = textureLod(weather_field, vec2(uv.x, clamp(uv.y, rim, 1.0 - rim)), 0.0);
	f.xy = clamp(f.xy + vec2(cover_bias, max(cover_bias, 0.0) * 0.45), vec2(0.0), vec2(1.0));
	return f;
}

// Trade winds, mid-latitude westerlies and polar easterlies, as a share of the mean drift.
float belt_drift(float sin_latitude) {
	float a = degrees(asin(clamp(abs(sin_latitude), 0.0, 1.0)));
	float tropics = 1.0 - smoothstep(25.0, 35.0, a);
	float polar = smoothstep(58.0, 66.0, a);
	return -0.6 * tropics + 0.9 * (1.0 - tropics) * (1.0 - polar) - 0.4 * polar;
}

// Cloud water density. A coarse sample skips the two finest scales and the ice streaks.
float cloud_water(vec3 p, vec4 weather, bool coarse) {
	float r = length(p);
	float h = (r - cloud_base) / max(cloud_top - cloud_base, 0.001);
	if (h <= 0.0 || h >= 1.0) { return 0.0; }
	float local_cover = weather.x;
	float local_mass = weather.y;
	float local_storm = weather.w;
	// Deep convection reaches the ice layer; a rain deck has a lower ceiling.
	float cap = 0.83 + 0.17 * local_storm;
	float ice_weight = coarse ? 0.0 : 1.0 - smoothstep(0.0, 0.60, max(local_storm, weather.z));
	if (h > cap && ice_weight <= 0.0) { return 0.0; }
	if (local_cover < 0.04) { return 0.0; }

	// The footprint drifts as a unit; only the smaller rolls shear with altitude.
	float belt = belt_drift(p.y / r);
	float turn = cloud_phase + (belt - 1.0) * 0.36 * sin(cloud_phase)
		+ 0.008 * h * sin(3.0 * cloud_phase);
	vec3 w = turn_about_pole(p, -turn);
	vec3 evolve = vec3(sin(cloud_phase), cos(cloud_phase), sin(2.0 * cloud_phase)) * 0.25;
	vec3 column = w * (cloud_base / r);
	float bank = textureLod(
		cloud_shape, column * 0.92 + vec3(0.63, 0.13, 0.74) + evolve * 0.35, 0.0).r;
	float warp = textureLod(
		cloud_shape, column * 2.35 + vec3(0.51, 0.73, 0.26) + evolve * 0.55, 0.0).r - 0.5;

	// A high, thin layer of ice drifts over the low banks and fades into storm towers.
	float ice = 0.0;
	if (h > 0.75 && ice_weight > 0.0) {
		vec3 high = w * 3.2;
		high.y += w.y * 11.0 + warp * 0.22;
		float strands = textureLod(cloud_shape, high + evolve * 0.85, 0.0).r;
		float layer = smoothstep(0.75, 0.86, h) * (1.0 - smoothstep(0.86, 1.0, h));
		ice = 6.0 * layer * smoothstep(0.47, 0.73, strands) * smoothstep(0.30, 0.61, bank)
			* smoothstep(0.12, 0.58, local_cover) * ice_weight;
	}

	// Broad banks set the footprint; cellular lobes give each updraft a rounded crown.
	if (h > cap) { return ice; }
	vec3 billow = w + vec3(0.0, 0.080 * warp, 0.0);
	float lobe = textureLod(
		cloud_erosion, billow * 1.85 + vec3(0.14, 0.31, 0.59) + evolve * 0.48, 0.0).r;
	float tower = smoothstep(0.33, 0.86, 0.39 * bank + 0.61 * lobe + 0.18 * warp);
	float top_h = mix(0.27 + 0.20 * local_mass, cap, tower);
	if (h > top_h + 0.15) { return ice; }

	float rolls = lobe;
	float detail = 0.49;
	if (!coarse) {
		rolls = textureLod(cloud_erosion, billow * 5.4 + vec3(0.16, 0.43, 0.51) + evolve, 0.0).r;
		vec3 fine = w * 16.5 + evolve * 1.35;
		fine.y += rolls * 0.16;
		detail = textureLod(cloud_shape, fine, 0.0).r;
	}
	float relief = 0.21 * (rolls - 0.50) + 0.11 * (detail - 0.49);
	float base_h = max(0.01, 0.10 + 0.12 * warp - 0.04 * local_mass - 0.55 * relief);
	top_h = min(cap, top_h + relief);
	float profile = smoothstep(base_h, base_h + 0.075, h)
		* (1.0 - smoothstep(top_h - 0.10, top_h, h));
	float mass = 0.48 * bank + 0.28 * lobe + 0.24 * rolls + 0.16 * warp;
	float edge = mass - mix(0.745, 0.30, local_cover) + 0.136 * (detail - 0.49);
	float body = smoothstep(-0.022, 0.059, edge) * mix(0.65, 1.40, rolls);
	// A raining stratiform deck closes the gaps between individual banks.
	float deck = smoothstep(0.60, 0.94, local_cover) * smoothstep(0.04, 0.65, weather.z);
	body = max(body, deck * (0.50 + 0.32 * rolls) * (1.0 - smoothstep(0.38, 0.74, h)));
	float depth_scale = clamp(0.044 / (cloud_top - cloud_base), 1.0, 1.8);
	return ice + depth_scale * mix(125.0, 165.0, local_mass) * profile * body;
}

// Sunlight reaching a height above the surface, reddened and cut off by the planet's limb.
vec3 irradiance(float mu, float height) {
	float dip = sqrt(2.0 * height * OPTICAL_HEIGHT_SCALE);
	float visible = smoothstep(-0.009, 0.009, mu + dip);
	float down = max(-mu, 0.0);
	float nearest = max(0.0, height - down * down / (2.0 * OPTICAL_HEIGHT_SCALE));
	float slope = max(mu, 0.0);
	float column = exp(-nearest / AIR_SCALE_HEIGHT)
		* inversesqrt(slope * slope + AIR_SCALE_HEIGHT * OPTICAL_HEIGHT_SCALE);
	column *= 1.0 + 0.85 * smoothstep(0.0, 0.035, down);
	return vec3(2.05, 2.01, 1.92) * visible * exp(-vec3(0.08, 0.20, 0.42) * column) * sun_tint;
}

// Two Henyey-Greenstein lobes: a forward silver lining and a soft back-scatter.
float cloud_scatter(float cos_theta) {
	const float g1 = 0.62;
	const float g2 = -0.25;
	float hg1 = (1.0 - g1 * g1)
		/ (4.0 * PI * pow(max(0.12, 1.0 + g1 * g1 - 2.0 * g1 * cos_theta), 1.5));
	float hg2 = (1.0 - g2 * g2)
		/ (4.0 * PI * pow(max(0.25, 1.0 + g2 * g2 - 2.0 * g2 * cos_theta), 1.5));
	return 0.57 + 1.55 * hg1 + 0.48 * hg2;
}

// Optical depth of cloud between p and the sun, along the beam in the cloud's own frame.
float sun_shadow(vec3 p, vec3 beam, vec4 weather) {
	// With CLOUD_LITE defined before this file, the cloud march gives way to one lit sheet.
#ifdef CLOUD_LITE
	return cloud_water(p + beam * 0.022, weather, true) * 0.045;
#else
	if (fine_light) {
		const vec4 offsets = vec4(0.0055, 0.016, 0.038, 0.080);
		const vec4 widths = vec4(0.011, 0.016, 0.030, 0.052);
		float tau = 0.0;
		for (int j = 0; j < 4; j++) {
			tau += cloud_water(p + beam * offsets[j], weather, false) * widths[j];
		}
		return tau;
	}
	return cloud_water(p + beam * 0.010, weather, true) * 0.018
		+ cloud_water(p + beam * 0.036, weather, true) * 0.038;
#endif
}

// own_depth is optical depth the caller already knows lies between p and the sun.
vec3 cloud_radiance(vec3 eye, vec3 p, vec3 ray, vec4 weather, float own_depth) {
	vec3 sun = sun_direction;
	vec3 radial = normalize(p);
	vec3 up = optical_up(eye, radial);
	float h = clamp((length(p) - cloud_base) / max(cloud_top - cloud_base, 0.001), 0.0, 1.0);
	float mu = dot(up, sun);
	vec3 sunbeam = irradiance(mu, length(p) - 1.0);
	float day = smoothstep(-0.045, 0.24, mu);
	float dusk = twilight_strength(mu);

	float tau = 0.0;
	if (sunbeam.r > 0.001) {
		vec3 tangent = sun - mu * up;
		vec3 beam = mu * radial + tangent
			- (up + radial) * (dot(tangent, radial) / (1.0 + dot(up, radial)));
		tau = (own_depth + sun_shadow(p, beam, weather)) * smoothstep(0.001, 0.06, sunbeam.r);
	}

	// Multiple scattering and a powder term give bright crests and shaded undersides.
	float direct_trans = exp(-tau * 1.18) + 0.235 * exp(-tau * 0.36);
	float powder = mix(0.74, 1.0, 1.0 - exp(-tau * 2.2));
	vec3 direct_light = sunbeam * (direct_trans * powder * cloud_scatter(dot(ray, sun)));
	// The underside over a shower is lit by its surroundings, with no silver lining.
	float wet_base = weather.z * weather.x * (1.0 - smoothstep(0.20, 0.75, h));
	direct_light *= 1.0 - 0.72 * wet_base;

	vec3 night_sky = vec3(0.005, 0.010, 0.025);
	vec3 dusk_sky = vec3(0.060, 0.100, 0.196);
	vec3 day_sky = mix(vec3(0.16, 0.23, 0.35), vec3(0.42, 0.52, 0.66), h);
	vec3 ambient = mix(night_sky, dusk_sky, dusk);
	// Warm light from the low horizon reaches cloud bases after the beam has left them.
	float facing = max(0.0, 0.5 + 0.5 * dot(ray, sun));
	ambient += vec3(0.165, 0.058, 0.026) * dusk * facing * facing * (1.0 - 0.8 * wet_base);
	ambient = mix(ambient, day_sky, day);
	ambient = mix(ambient, vec3(0.22, 0.255, 0.29), wet_base * day * 0.65);
	ambient *= mix(0.56, 1.08, h) * (1.0 - 0.50 * weather.y) * (0.72 + 0.28 * exp(-0.25 * tau));

	vec3 flash_light = vec3(0.0);
	if (flash.w > 0.001) {
		vec3 to_flash = p - flash.xyz;
		flash_light = vec3(0.78, 0.86, 1.0) * flash.w * exp(-dot(to_flash, to_flash) / 0.055) * 4.8;
	}

	// Sunlit tops need room for highlights when seen from orbit.
	direct_light *= mix(0.91, 0.54, smoothstep(cloud_top, 1.48, length(eye)));
	return ambient + direct_light + flash_light;
}

#ifdef CLOUD_LITE

// Where a ray meets the single cloud sheet, or a negative distance when it never does.
float sheet_distance(vec3 o, vec3 d) {
	float level = mix(cloud_base, cloud_top, LITE_SHEET_LEVEL);
	vec2 sheet = sphere_interval(o, d, level);
	if (sheet.y <= 0.0) { return -1.0; }
	if (dot(o, o) < level * level) { return sheet.y; }
	return sheet.x;
}

// The whole deck as one lit sheet: premultiplied colour and opacity.
vec4 cloud_sheet(vec3 o, vec3 d, float end_distance) {
	float dist = sheet_distance(o, d);
	if (dist < 0.0 || dist > end_distance) { return vec4(0.0); }
	vec3 p = o + d * dist;
	vec3 radial = normalize(p);
	vec4 weather = sample_weather(radial);
	float water = cloud_water(p, weather, true);
	if (water < 0.025) { return vec4(0.0); }
	float slant = max(abs(dot(d, radial)), 0.22);
	float depth = LITE_SHEET_DEPTH * (1.0 + 3.0 * weather.x * weather.y);
	float alpha = 1.0 - exp(-water * depth / slant);
	// Seen from below, the sheet's own thickness lies between the eye and the sun.
	float own_depth = dot(o, o) < dot(p, p) ? water * LITE_SHEET_DEPTH * 1.5 : 0.0;
	return vec4(cloud_radiance(o, p, d, weather, own_depth) * alpha, alpha);
}

#else

void cloud_segment(vec3 o, vec3 d, vec2 bounds, float jitter,
		inout vec4 cloud, inout float optical_center) {
	float span = bounds.y - bounds.x;
	if (span <= 0.0 || cloud.a > 0.99) { return; }
	float step_size = span / float(cloud_steps);
	for (int i = 0; i < MAX_CLOUD_STEPS; i++) {
		if (i >= cloud_steps || cloud.a > 0.99) { break; }
		float dist = bounds.x + (float(i) + jitter) * step_size;
		vec3 p = o + dist * d;
		vec4 weather = sample_weather(normalize(p));
		float water = cloud_water(p, weather, false);
		if (water < 0.025) { continue; }
		float w = (1.0 - cloud.a) * (1.0 - exp(-water * step_size));
		cloud.rgb += w * cloud_radiance(o, p, d, weather, 0.0);
		cloud.a += w;
		optical_center += dist * w;
	}
}

#endif

void air_segment(vec3 o, vec3 d, vec2 bounds, int max_steps, inout vec3 light, inout vec3 trans) {
	float span = bounds.y - bounds.x;
	if (span <= 0.0) { return; }
	int steps = int(clamp(ceil(span * 16.0), 1.0, float(max_steps)));
	float ds = span / float(steps);
	vec3 sun = sun_direction;
	float ct = dot(d, sun);
	float rayleigh_phase = 0.75 * (1.0 + ct * ct);
	float mie_phase = 0.24 + 0.50 / pow(max(0.16, 1.45 - 1.30 * ct), 1.4);
	float sunward = pow(clamp(0.53 + 0.47 * ct, 0.0, 1.0), 3.0);
	for (int i = 0; i < MAX_AIR_STEPS; i++) {
		if (i >= steps) { break; }
		vec3 p = o + d * (bounds.x + (float(i) + 0.5) * ds);
		float r = length(p);
		float h = max(0.0, r - 1.0);
		vec3 radial = p / max(r, 0.001);
		vec3 up = optical_up(o, radial);
		float mu = dot(up, sun);
		vec4 weather = sample_weather(radial);
		float deck = smoothstep(0.5, 0.98, weather.x) * weather.y;
		float below_cloud = 1.0 - smoothstep(cloud_base - 1.0, cloud_top - 1.0, h);
		vec3 b = molecular_scattering * 0.56 * exp(-h / AIR_SCALE_HEIGHT);
		// Dry aerosol and the water in a precipitating column are separate.
		float dust = aerosol_extinction * exp(-h / DUST_SCALE_HEIGHT) * (1.0 - 0.5 * weather.z);
		float mist = (0.40 * weather.z + 1.70 * weather.z * weather.z) * below_cloud;
		float m = dust + mist;
		vec3 ext = b + vec3(m);
		vec3 tau = exp(-ext * ds);
		float evening = twilight_strength(mu);
		float horizon = exp(-abs(dot(up, d)) * 4.4);
		vec3 solar = irradiance(mu, h) * (1.0 - 0.80 * deck * below_cloud);
		vec3 diffuse = vec3(0.004, 0.008, 0.021) + vec3(0.050, 0.098, 0.225) * evening;
		diffuse += vec3(0.255, 0.080, 0.028) * evening * sunward * horizon * (1.0 - 0.70 * deck);
		vec3 cloudy_sky = vec3(0.19, 0.22, 0.26) * deck * below_cloud * smoothstep(-0.10, 0.30, mu);
		// Droplets below a rain deck see the whole luminous sky, not only the solar beam.
		vec3 wet_sky = mix(
			vec3(0.008, 0.011, 0.016), vec3(0.22, 0.25, 0.29), smoothstep(-0.12, 0.22, mu));
		vec3 mist_light = mix(mie_phase * solar, wet_sky, deck * below_cloud);
		vec3 source = ((rayleigh_phase * b + mie_phase * dust) * solar + mist * mist_light
			+ ext * (diffuse + cloudy_sky)) / max(ext, vec3(0.0001));
		light += trans * (1.0 - tau) * source;
		trans *= tau;
	}
}

// In-scattered light and what is left of the background along a ray that ends at end_distance.
void atmosphere(vec3 o, vec3 d, float end_distance, float jitter,
		out vec3 radiance, out vec3 trans) {
	radiance = vec3(0.0);
	trans = vec3(1.0);
	vec2 air = air_interval(o, d, end_distance);
	if (air.y <= air.x) { return; }
	vec4 clouds = vec4(0.0);
	float mid = air.y;
#ifdef CLOUD_LITE
	clouds = cloud_sheet(o, d, air.y);
	if (clouds.a > 0.0) { mid = clamp(sheet_distance(o, d), air.x, air.y); }
#else
	vec2 outer = sphere_interval(o, d, cloud_top);
	vec2 inner = sphere_interval(o, d, cloud_base);
	outer = vec2(max(outer.x, air.x), min(outer.y, air.y));
	// Keep both halves when the ray just misses the lower boundary, or the limb is undersampled.
	if (inner.x > inner.y) { inner = vec2(-dot(o, d)); }
	float sum = 0.0;
	cloud_segment(o, d, vec2(outer.x, min(outer.y, inner.x)), jitter, clouds, sum);
	cloud_segment(o, d, vec2(max(outer.x, inner.y), outer.y), jitter, clouds, sum);
	if (clouds.a > 0.001) { mid = clamp(sum / max(clouds.a, 0.001), air.x, air.y); }
#endif
	air_segment(o, d, vec2(air.x, mid), air_steps, radiance, trans);
	radiance += trans * clouds.rgb;
	trans *= 1.0 - clouds.a;
	air_segment(o, d, vec2(mid, air.y), air_steps, radiance, trans);
}
