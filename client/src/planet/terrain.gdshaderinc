// Planet ground: patches lifted from height tiles, textured up close, taking snow and water.
#include "res://src/sky/display.gdshaderinc"
#ifdef PLANET_LAMPS_ON
#include "res://src/planet/lamps.gdshaderinc"
#endif
#define WEB_FRAME_LIGHT
#include "res://src/sky/web_frame.gdshaderinc"

// Red and green hold a 16-bit height (low byte, high byte); blue is the water cover.
uniform sampler2D height_map : filter_linear, repeat_disable;
// The map's colours are worked with as they are stored, display-encoded. Only the Compatibility
// renderer hands a colour over untouched; for the others it must not be marked as one.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform sampler2D colour_map : source_color, filter_linear, repeat_disable;
#else
uniform sampler2D colour_map : filter_linear, repeat_disable;
#endif
uniform sampler2D grain_map : filter_linear_mipmap, repeat_enable;
// Close-range ground, one texture per layer: colours are display-encoded and decoded here.
uniform sampler2DArray ground_maps : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_bumps : filter_linear_mipmap_anisotropic, repeat_enable;

// Optional map of the globe, longitude across and latitude down: alpha is the climate class.
uniform sampler2D regions : hint_default_white, filter_nearest, repeat_disable;
uniform mat3 face_axes;
// xy is the patch's corner on its face, zw its size, both in face coordinates from 0 to 1.
uniform vec4 patch_rect;
// Maps the patch's own 0 to 1 onto the tile it reads: xy offset, zw scale.
uniform vec4 tile_rect;
// One height sample of the tile, measured in face coordinates.
uniform float tile_step;
uniform float skirt;
// Above 0.5 where the patch's vertices are closer together than the tile's samples.
uniform float smoothing;

// x is the first sample's centre and y the span of the tile, in texture coordinates.
uniform vec2 tile_layout;
uniform float texel;
#ifdef HAS_VOLUMES
// Where rock with passages stands in for the tiles: unit centres and cosines of angular radii.
uniform int volume_count = 0;
uniform vec4 volume_zones[8];
#endif
uniform float radius;
// Metres of ground for the atlas's reference height.
uniform float relief;
uniform float height_gain;
uniform float height_bias;

uniform float normal_strength : hint_range(0.0, 3.0) = 1.2;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.8;
uniform float shade_emission : hint_range(0.0, 1.0) = 0.08;
// 0 reads grass, rock and dry sand only and no bumps, 1 adds gravel, wet sand, variation and
// bumps, 2 adds pebbles.
uniform int ground_quality : hint_range(0, 2) = 1;
// Weather at the viewer: rain falling now, the water film it leaves, and the snow lying.
uniform float local_rain : hint_range(0.0, 1.0) = 0.0;
uniform float ground_wetness : hint_range(0.0, 1.0) = 0.0;
uniform float ground_snow : hint_range(0.0, 1.0) = 0.0;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform vec3 beach_color : source_color = vec3(0.76, 0.73, 0.51);
uniform vec3 grass_color : source_color = vec3(0.48, 0.52, 0.27);
uniform vec3 forest_color : source_color = vec3(0.23, 0.32, 0.16);
uniform vec3 rock_color : source_color = vec3(0.48, 0.46, 0.37);
uniform vec3 snow_color : source_color = vec3(0.88, 0.91, 0.95);
#else
uniform vec3 beach_color = vec3(0.76, 0.73, 0.51);
uniform vec3 grass_color = vec3(0.48, 0.52, 0.27);
uniform vec3 forest_color = vec3(0.23, 0.32, 0.16);
uniform vec3 rock_color = vec3(0.48, 0.46, 0.37);
uniform vec3 snow_color = vec3(0.88, 0.91, 0.95);
#endif

const float QUARTER = 0.78539816339;
const float HALF = 1.57079632679;
// The detail was drawn for a map whose unit is this many metres at this planet's size.
const float DETAIL_UNIT = 0.489;
const float GRAIN_TEXELS = 64.0;
// How many metres of the ground textures' own scale fit in one metre of this small world.
const float GROUND_SCALE = 1.6;
// Linear-light means of the ground textures, so that each only adds and removes light.
const float GRASS_MEAN = 0.205;
const float GRAVEL_MEAN = 0.50;
const float ROCK_MEAN = 0.16;
const float VARIATION_MEAN = 0.145;
const vec3 GRASS_COLOUR = vec3(0.10, GRASS_MEAN, 0.035);
const vec3 GRAVEL_COLOUR = vec3(0.53, 0.49, 0.41);
const float SAND_MEAN = 0.452;
const float WET_SAND_MEAN = 0.295;
// Layers of ground_maps and of ground_bumps, in the order the texture baker lays them out.
const float GRASS = 0.0;
const float GRAVEL = 1.0;
const float ROCK = 2.0;
const float SAND = 3.0;
const float WET_SAND = 4.0;
const float GRASS_BUMP = 0.0;
const float ROCK_BUMP = 1.0;
const float SAND_BUMP = 2.0;
// The richer layers a map may add after those: meadow turf, cliff and river cobbles.
const float TURF = 5.0;
const float CLIFF = 6.0;
const float COBBLES = 7.0;
const float TURF_BUMP = 3.0;
const float CLIFF_BUMP = 4.0;
const float COBBLES_BUMP = 5.0;
// How finely each layer is laid over the ground; frost reads the sand layers.
const float TURF_SCALE = 0.47;
const float CLIFF_SCALE = 0.099;
const float COBBLES_SCALE = 0.59;
const float GRASS_SCALE = 0.39;
const float ROCK_SCALE = 0.183;
const float SAND_SCALE = 0.556;
const float FROST_SCALE = 0.443;
const vec3 ROCK_COLOUR = vec3(0.157, 0.143, 0.071);
// A projection plane lighter than this is not read at all.
const float PLANE_FLOOR = 0.02;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
// Up close: how much of the ground's hue comes from its texture, the rest from the map; and how
// far a texture's brightness is pulled to the map's.
const float GROUND_HUE = 0.55;
const float SAND_HUE = 0.7;
const float MAP_BRIGHTNESS = 0.6;

varying vec3 planet_position;
varying vec3 up_direction;
#ifdef IS_VOLUME
varying vec3 rock_normal;
#else
varying vec3 tangent_u;
varying vec3 tangent_v;
varying vec2 tile_uv;
#endif
// 0 on the ground itself, rising to 1 down the skirt that hangs from a patch's rim.
varying float skirt_share;

float height_at(vec2 uv) {
	vec2 bytes = textureLod(height_map, uv, 0.0).rg;
	return dot(bytes, vec2(255.0, 65280.0)) * height_gain + height_bias;
}

// Catmull-Rom weights of the four samples around a fraction between the middle two.
vec4 spline(float t) {
	return vec4(((2.0 - t) * t - 1.0) * t, (3.0 * t - 5.0) * t * t + 2.0,
		((4.0 - 3.0 * t) * t + 1.0) * t, (t - 1.0) * t * t) * 0.5;
}

// The height through the samples as a smooth curve; it matches the CPU's answer between them.
float smooth_height_at(vec2 uv) {
	vec2 at = uv / texel - 0.5;
	ivec2 cell = clamp(ivec2(floor(at)), ivec2(1), textureSize(height_map, 0) - 3);
	vec4 across = spline(at.x - float(cell.x));
	vec4 down = spline(at.y - float(cell.y));
	float sum = 0.0;
	for (int row = 0; row < 4; row++) {
		for (int column = 0; column < 4; column++) {
			vec2 bytes = texelFetch(height_map, cell + ivec2(column - 1, row - 1), 0).rg;
			sum += dot(bytes, vec2(255.0, 65280.0)) * across[column] * down[row];
		}
	}
	return sum * height_gain + height_bias;
}

#ifdef IS_VOLUME
void vertex() {
	planet_position = VERTEX;
	up_direction = normalize(VERTEX);
	rock_normal = NORMAL;
	skirt_share = 0.0;
}
#else
void vertex() {
	vec2 at = patch_rect.xy + VERTEX.xz * patch_rect.zw;
	vec2 slant = tan((at * 2.0 - 1.0) * QUARTER);
	vec3 cube = face_axes * vec3(slant, 1.0);
	float reach = length(cube);
	vec3 up = cube / reach;
	vec2 turn = HALF * (1.0 + slant * slant);
	vec3 along_u = face_axes[0] * turn.x;
	vec3 along_v = face_axes[1] * turn.y;
	tangent_u = (along_u - up * dot(up, along_u)) / reach;
	tangent_v = (along_v - up * dot(up, along_v)) / reach;
	tile_uv = tile_layout.x + (tile_rect.xy + VERTEX.xz * tile_rect.zw) * tile_layout.y;
	up_direction = up;
	skirt_share = VERTEX.y;
	float ground = smoothing > 0.5 ? smooth_height_at(tile_uv) : height_at(tile_uv);
	planet_position = up * (radius + ground - VERTEX.y * skirt);
	VERTEX = planet_position;
	NORMAL = up;
}
#endif

vec4 grain(vec3 at, vec3 weights) {
	at /= GRAIN_TEXELS;
	return texture(grain_map, at.zy) * weights.x + texture(grain_map, at.xz) * weights.y
		+ texture(grain_map, at.xy) * weights.z;
}

// A place on the ground in texture metres, with its footprint on screen, so that textures can
// be read inside branches.
struct Spot {
	vec3 at;
	vec3 across;
	vec3 down;
	vec3 weights;
};

Spot scaled(Spot spot, float scale) {
	return Spot(spot.at * scale, spot.across * scale, spot.down * scale, spot.weights);
}

// A layer of the ground textures projected along the planet's axes. Only the planes the ground
// faces are read: one over most of the planet, two or three where it turns between axes.
vec3 ground(float layer, Spot spot) {
	vec3 sum = vec3(0.0);
	if (spot.weights.x > 0.0) {
		sum += textureGrad(ground_maps, vec3(spot.at.zy, layer), spot.across.zy, spot.down.zy).rgb
			* spot.weights.x;
	}
	if (spot.weights.y > 0.0) {
		sum += textureGrad(ground_maps, vec3(spot.at.xz, layer), spot.across.xz, spot.down.xz).rgb
			* spot.weights.y;
	}
	if (spot.weights.z > 0.0) {
		sum += textureGrad(ground_maps, vec3(spot.at.xy, layer), spot.across.xy, spot.down.xy).rgb
			* spot.weights.z;
	}
	return display_decode(sum);
}

// A normal map layer read the same way, each plane's tilt turned back to the planet's axes.
vec3 bump(float layer, Spot spot) {
	vec3 sum = vec3(0.0);
	if (spot.weights.x > 0.0) {
		vec3 at = vec3(spot.at.zy, layer);
		vec2 tilt = textureGrad(ground_bumps, at, spot.across.zy, spot.down.zy).rg;
		sum += vec3(0.0, tilt.yx - 0.5) * spot.weights.x;
	}
	if (spot.weights.y > 0.0) {
		vec3 at = vec3(spot.at.xz, layer);
		vec2 tilt = textureGrad(ground_bumps, at, spot.across.xz, spot.down.xz).rg;
		sum += vec3(tilt.x - 0.5, 0.0, tilt.y - 0.5) * spot.weights.y;
	}
	if (spot.weights.z > 0.0) {
		vec3 at = vec3(spot.at.xy, layer);
		vec2 tilt = textureGrad(ground_bumps, at, spot.across.xy, spot.down.xy).rg;
		sum += vec3(tilt - 0.5, 0.0) * spot.weights.z;
	}
	return sum;
}

float hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// A vector lying in the axis plane the ground faces most, from its two coordinates there.
vec3 lifted(vec2 planar, vec3 weights) {
	if (weights.x > 0.5) {
		return vec3(0.0, planar.y, planar.x);
	}
	return weights.y > 0.5 ? vec3(planar.x, 0.0, planar.y) : vec3(planar, 0.0);
}

// The coordinates of a place in that same plane.
vec2 flattened(vec3 place, vec3 weights) {
	if (weights.x > 0.5) {
		return place.zy;
	}
	return weights.y > 0.5 ? place.xz : place.xy;
}

// The slope of rings spreading from raindrops that land, one per cell, on standing water.
vec2 ripples(vec2 at, float time) {
	vec2 cell = floor(at);
	vec2 centre = cell + 0.25 + 0.5 * vec2(hash(cell), hash(cell + 7.3));
	float age = fract(time * 0.9 + hash(cell + 3.1));
	vec2 away = at - centre;
	float reach = length(away);
	float ring = sin((reach - age * 0.6) * 42.0) * smoothstep(0.12, 0.0, abs(reach - age * 0.6));
	return away / max(reach, 0.001) * ring * (1.0 - age);
}

// Rock beds dip through the hills. Their coordinates stay continuous across the cube faces.
vec3 strata(vec3 place, vec4 broad, vec4 middle) {
	float dip = length(place) - radius + dot(place, vec3(0.21, -0.13, 0.1));
	float band = dip + 2.7 * (broad.r - 0.5) + 0.35 * (middle.b - 0.5);
	float along = dot(place, vec3(-0.53, 0.64, 0.47));
	vec3 beds = texture(grain_map, vec2(along * 0.22, band * 1.43) / GRAIN_TEXELS).rgb;
	vec3 iron = vec3(0.11, 0.03, -0.10) * (beds.g - 0.5);
	float joints = (1.0 - smoothstep(0.08, 0.28, beds.b)) * 0.16;
	return vec3(1.0 + 0.30 * (beds.r - 0.5) - joints) + iron;
}

void fragment() {
	vec3 up = normalize(up_direction);
#ifdef IS_VOLUME
	float height = length(planet_position) - radius;
	vec3 normal = normalize(rock_normal);
	vec3 source = COLOR.rgb;
	float cover = COLOR.a;
	vec3 weights = pow(abs(normal), vec3(5.0));
#else
#ifdef HAS_VOLUMES
	for (int zone = 0; zone < volume_count; zone++) {
		if (dot(up, volume_zones[zone].xyz) >= volume_zones[zone].w) {
			discard;
		}
	}
#endif
	float height = height_at(tile_uv);
	vec2 rise = vec2(
		height_at(tile_uv + vec2(texel, 0.0)) - height_at(tile_uv - vec2(texel, 0.0)),
		height_at(tile_uv + vec2(0.0, texel)) - height_at(tile_uv - vec2(0.0, texel))
	) * normal_strength / (2.0 * tile_step);
	float reach = radius + height;
	vec3 along_v = tangent_v * reach + up * rise.y;
	vec3 normal = normalize(cross(along_v, tangent_u * reach + up * rise.x));
	vec3 source = texture(colour_map, tile_uv).rgb;
	float cover = texture(height_map, tile_uv).b;
	vec3 weights = pow(abs(up), vec3(5.0));
#endif
	float slope = length(cross(normal, up)) / max(dot(normal, up), 0.05);

	// The map's own look. The transform holds the scene's units to a metre, and the distance to the
	// eye is wanted in metres.
	float unit_squared = dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	float range = unit_squared == 1.0 ? length(VERTEX) : length(VERTEX) * inversesqrt(unit_squared);
	// A map with the richer layers has its woods, paths and snow in the atlas already.
	bool rich = textureSize(ground_maps, 0).z > int(COBBLES)
		&& textureSize(ground_bumps, 0).z > int(COBBLES_BUMP);
	float fade = rich && ground_quality > 1 ? 282.0 : 180.0;
	float near = 1.0 - smoothstep(52.0, fade, range);
	float close = near * detail_strength;
	weights /= dot(weights, vec3(1.0));
	vec3 at = planet_position / DETAIL_UNIT;
	vec4 broad = grain(at * 0.065, weights);
	vec4 middle = grain(at * 0.26 + 17.3, weights);
	float patches = broad.r * 0.57 + middle.g * 0.28 + middle.b * 0.15;
	float level = height / max(relief, 0.001);
	float green = smoothstep(-0.025, 0.08, source.g - source.r)
		* smoothstep(0.02, 0.10, source.g - source.b);
	float arid = smoothstep(0.02, 0.13, source.r - source.g);
	float icy = smoothstep(0.46, 0.75, min(source.r, min(source.g, source.b)));
	vec4 canopy = vec4(0.5);
	if (ground_quality > 0) {
		canopy = mix(canopy, grain(at * 0.95 + 5.1, weights), near);
	}
	vec3 colour = source;
	float stone = smoothstep(0.35, 1.0, slope) * (1.0 - icy);
	float frozen = icy * smoothstep(0.82, 0.90, abs(up.y));
	float low = (1.0 - smoothstep(0.02, 0.10, level)) * (1.0 - frozen);
	float bank = 0.0;
	float pack = 0.0;
	float tropical = 0.0;
	float mediterranean = 0.0;
	float humid = 0.0;
	vec3 beach_tint = beach_color;
	if (rich) {
		vec2 coord = vec2(atan(up.x, up.z), -2.0 * asin(clamp(up.y, -1.0, 1.0))) / TAU + 0.5;
		float climate = texture(regions, coord).a;
		pack = 1.0 - step(0.17, climate);
		mediterranean = step(0.17, climate) - step(0.40, climate);
		humid = step(0.40, climate) - step(0.55, climate);
		tropical = step(0.55, climate) - step(0.91, climate);
		beach_tint = mix(beach_tint, vec3(0.85, 0.755, 0.58), mediterranean);
		beach_tint = mix(beach_tint, vec3(0.944, 0.904, 0.772), tropical);
		beach_tint = mix(beach_tint, vec3(0.73, 0.655, 0.49), humid);
		// Only the ocean has sandy shores.
		low = (1.0 - smoothstep(0.55, 2.2, height)) * (1.0 - pack);
		bank = smoothstep(0.05, 0.53, cover + 0.12 * (middle.b - 0.5)) * (1.0 - low) * (1.0 - pack);
		float drift = 0.13 * (middle.a - 0.5) + 0.12 * (canopy.b - 0.5);
		float frost = min(source.r, source.g) + 0.38 * max(0.0, source.b - source.r);
		icy = smoothstep(0.58, 0.81, frost + drift) * smoothstep(23.0, 34.0, height);
		// Snow breaks into flutings where steep exposed faces meet the firn line.
		float ribs = 0.94 * (middle.a - 0.5) + 0.72 * (canopy.b - 0.5);
		float exposed = smoothstep(1.16, 2.05, slope + ribs + 0.5 * (broad.r - 0.5));
		exposed *= smoothstep(24.0, 37.0, height) * (1.0 - smoothstep(240.0, 500.0, range));
		icy *= 1.0 - exposed;
		if (pack > 0.0) {
			icy = smoothstep(0.35, 0.66, frost + 0.8 * drift);
			icy = max(icy, 0.80 * smoothstep(0.06, 0.20, source.b - source.r));
			exposed *= 0.26;
		}
		float cliff = smoothstep(0.64, 1.39, slope + 0.4 * (patches - 0.5) - 0.41 * green);
		stone = max(cliff, smoothstep(20.0, 32.0, height) * (1.0 - green))
			* (1.0 - icy) * (1.0 - bank);
		colour = mix(source, vec3(0.42, 0.43, 0.44), stone * (0.16 + green * 0.66));
		colour = mix(colour, vec3(0.36, 0.37, 0.39), exposed * 0.79);
		float bedding = stone * (1.0 - smoothstep(48.0, 189.0, range)) * detail_strength;
		colour = mix(colour, colour * vec3(1.10, 1.025, 0.91), mediterranean * stone);
		colour *= mix(vec3(1.0), vec3(0.93, 1.02, 1.03), humid * green);
		colour *= mix(vec3(1.0), strata(planet_position, broad, middle), bedding);
		colour *= 1.0 + (patches - 0.5) * 0.30 * (1.0 - icy);
		colour *= 1.0 + (middle.g + canopy.r - 1.0) * (0.13 * stone + 0.034);
		vec3 firn = mix(vec3(0.67, 0.79, 0.86), snow_color, smoothstep(0.23, 0.6, broad.g));
		colour = mix(colour, firn, icy * (0.45 - 0.24 * pack));
		if (pack > 0.0) {
			// Wind-raked firn and blue translucent faces of pressure ridges.
			float bands = dot(planet_position.xz, vec2(0.58, 1.42))
				+ 3.9 * broad.g + 0.96 * middle.a;
			float flutes = sin(bands * 2.5) + 0.53 * sin(6.4 * bands + 2.3 * middle.b);
			float glaze = smoothstep(0.15, 0.90, slope + 0.34 * (patches - 0.5));
			colour *= 1.0 + icy * near * (0.022 * flutes + 0.072 * (canopy.g - 0.5));
			colour = mix(colour, vec3(0.32, 0.66, 0.79), icy * glaze * 0.27);
		}
	} else {
		vec3 meadow = mix(grass_color * 0.73, grass_color * 1.32, patches);
		colour = mix(source, meadow, green * (1.0 - arid) * 0.65 * (0.25 + 0.75 * near));
		colour *= 0.91 + patches * 0.18;
		float woodland = smoothstep(0.42, 0.64, patches) * green * (1.0 - arid) * (1.0 - icy);
		float crown = smoothstep(0.5, 0.72, canopy.a);
		float crown_light = clamp(0.75 + (canopy.r - 0.5) * 1.8, 0.4, 1.3);
		vec3 woods = forest_color * mix(0.85, 0.45 + crown_light * crown * 1.1, near);
		colour = mix(colour, woods, woodland * detail_strength * (0.72 + crown * 0.25));
		colour = mix(colour, rock_color * 0.995, stone * 0.62);
	}
	float beach = smoothstep(0.12, 0.50, cover) * low;
	colour = mix(colour, beach_tint * 0.99, beach * 0.88);
	float sunk = smoothstep(0.35, 0.6, cover) * (1.0 - smoothstep(-0.002, 0.0, level));
	vec3 seabed = mix(rock_color * 0.72, beach_tint * 0.7, 1.0 - smoothstep(0.0, 0.08, -level));
	seabed = mix(seabed, vec3(0.68, 0.83, 0.69) * (0.80 + 0.4 * patches), tropical);
	seabed = mix(seabed, vec3(0.33, 0.56, 0.68), pack);
	colour = mix(colour, seabed, sunk);
	float shore = (1.0 - smoothstep(-0.02, 0.3, height)) * smoothstep(0.12, 0.5, cover);
	shore = max(shore, bank * smoothstep(0.33, 0.83, cover) * 0.67);
	colour *= 1.0 - 0.43 * shore;

	// Up close the map colour tints real ground: grass on soil, gravel where dry or worn, rock
	// on slopes, sand on the shore. Each texture only adds and removes light round its mean.
	vec3 light = display_decode(colour);
	float basin = middle.a * 0.5 + canopy.b * 0.5;
	float hollow = broad.g * 0.6 + middle.a * 0.4;
	float worn = (1.0 - green * (1.0 - arid)) * smoothstep(0.38, 0.62, middle.r);
	if (rich) {
		float edge = 0.30 * (middle.g - 0.5) + 0.26 * (canopy.r - 0.5);
		worn = max(bank, smoothstep(0.16, 0.86, 1.0 - green + edge));
	}
	float rocky = stone;
	// The beach reaches further inland here than the map paints it, with a ragged edge, and a
	// little way out under the water.
	float strand = smoothstep(0.03, 0.30, cover + (middle.b - 0.5) * 0.1) * low;
	float sandy = max(strand, sunk * (1.0 - pack)) * (1.0 - smoothstep(0.0, 0.8, -height));
	float soaked = max(max(shore, ground_wetness), step(height, 0.0));
	if (close > 0.001 && skirt_share < 0.01) {
		vec3 metres = planet_position * GROUND_SCALE;
		if (rich) {
			metres += 1.22 * broad.rgb + 0.26 * middle.gbr;
		}
		vec3 facing = pow(abs(normal), vec3(8.0));
		facing = max(facing / dot(facing, vec3(1.0)) - PLANE_FLOOR, vec3(0.0));
		Spot spot = Spot(metres, dFdx(metres), dFdy(metres), facing / dot(facing, vec3(1.0)));
		bool is_fine = ground_quality > 0;
		bool is_all_sand = sandy > 0.99;
		vec3 grass = GRASS_COLOUR;
		bool has_grass = !is_all_sand && (!rich || max(max(worn, stone), icy) < 0.99);
		if (has_grass) {
			grass = ground(rich ? TURF : GRASS, scaled(spot, rich ? TURF_SCALE : GRASS_SCALE));
		}
		float variation = VARIATION_MEAN + (broad.b - 0.5) * 0.12;
		if (is_fine && !is_all_sand) {
			if (rich) {
				// Run a second scale across the first to break up repeats.
				Spot other = Spot(spot.at.zxy, spot.across.zxy, spot.down.zxy, spot.weights.zxy);
				float high = smoothstep(0.18, 0.83, stone + icy);
				if (high > 0.01) {
					variation += (ground(CLIFF, scaled(other, 0.037)).g - 0.20) * 0.53 * high;
				}
				if (has_grass && high < 0.99) {
					vec3 tufts = ground(TURF, scaled(other, 0.303));
					grass = mix(grass, tufts, (0.37 + 0.56 * (patches - 0.5)) * (1.0 - high));
				}
			} else {
				variation = ground(ROCK, scaled(spot, 0.034)).g;
			}
		}
		rocky = clamp(stone + 0.54 * (variation - 0.23), 0.0, 1.0) * (1.0 - sandy);
		if (rich) {
			rocky = smoothstep(0.01, 0.99, stone + 0.37 * (variation - VARIATION_MEAN));
		}
		float bare = max(rocky, worn);
		vec3 rock = ROCK_COLOUR;
		if (rocky > 0.01) {
			rock = ground(rich ? CLIFF : ROCK, scaled(spot, rich ? CLIFF_SCALE : ROCK_SCALE));
		}
		vec3 gravel = GRAVEL_COLOUR;
		bool has_gravel = rich ? (worn > 0.01 && max(rocky, icy) < 0.99) : is_fine && bare > 0.01;
		if (has_gravel) {
			gravel = ground(rich ? COBBLES : GRAVEL, scaled(spot, rich ? COBBLES_SCALE : 0.67));
		}
		float micro = mix((grass.g - GRASS_MEAN) * 8.0, (gravel.g - GRAVEL_MEAN) * 3.2, worn);
		micro = mix(micro, (rock.r - ROCK_MEAN) * 5.0 + (gravel.g - GRAVEL_MEAN), rocky);
		vec3 material = mix(mix(grass, gravel, worn), rock, 0.8 * rocky);
		if (rich) {
			material = mix(mix(grass, gravel, worn), rock, rocky);
			float mean = mix(mix(0.207, 0.161, worn), 0.20, rocky);
			micro = (material.g - mean) * mix(2.24, 2.55, rocky);
		}
		vec3 base = light;
		if (sandy > 0.01) {
			// Dry sand above the waterline, the damp scan where waves or rain have wetted it.
			vec3 sand = ground(SAND, scaled(spot, SAND_SCALE));
			float grains = (sand.g - SAND_MEAN) * 2.5;
			if (is_fine && soaked > 0.01) {
				vec3 wet_sand = ground(WET_SAND, scaled(spot, 0.535));
				sand = mix(sand, wet_sand * (SAND_MEAN / WET_SAND_MEAN), soaked);
				grains = mix(grains, (wet_sand.g - WET_SAND_MEAN) * 2.6, soaked);
			}
			material = mix(material, sand, sandy);
			micro = mix(micro, grains, sandy);
			vec3 beach_light = display_decode(beach_tint * 0.99 * (1.0 - 0.43 * shore));
			base = mix(base, mix(beach_light, display_decode(seabed), step(height, 0.0)), sandy);
		}
		micro += (canopy.g - 0.5) * 0.28 + (middle.r - 0.5) * 0.22;
		if (ground_quality > 1) {
			Spot pebbles = Spot(spot.at.yzx, spot.across.yzx, spot.down.yzx, spot.weights.yzx);
			float flecks = ground(GRAVEL, scaled(pebbles, 1.57)).g;
			float underfoot = (1.0 - smoothstep(2.0, 16.0, range)) * (1.0 - sandy);
			micro += underfoot * (flecks - GRAVEL_MEAN) * 1.24;
		}
		// The textures give the ground its own hue; the map keeps most of its brightness.
		float match_light = rich ? mix(0.94, MAP_BRIGHTNESS, sandy) : MAP_BRIGHTNESS;
		material *= pow(dot(base, LUMA) / max(dot(material, LUMA), 0.02), match_light);
		float tint = (rich ? 0.27 : GROUND_HUE) * (1.0 - icy);
		vec3 tinted = mix(base, material, mix(tint, SAND_HUE - tropical * 0.40, sandy));
		float mottle = 2.6 * (variation - VARIATION_MEAN) * (1.0 - sandy);
		if (rich) {
			float crystals = (canopy.r - 0.5) * 0.11;
			if (icy > 0.01 && is_fine) {
				crystals += (ground(SAND, scaled(spot, FROST_SCALE)).g - SAND_MEAN) * 1.25;
			}
			micro = mix(micro, crystals, icy);
			mottle *= 1.0 - 0.79 * icy;
		}
		tinted *= clamp(1.0 + micro + mottle, 0.40, 1.64);
		light = mix(light, tinted, close);
		hollow = mix(hollow, hollow * 0.6 + 0.4 * clamp(0.5 + micro * 1.5, 0.0, 1.0), close);
		if (is_fine) {
			vec3 tilt = vec3(0.0);
			if (has_grass) {
				tilt = rich ? 2.75 * bump(TURF_BUMP, scaled(spot, TURF_SCALE))
					: 5.3 * bump(GRASS_BUMP, scaled(spot, GRASS_SCALE));
			}
			if (rich) {
				if (has_gravel) {
					tilt = mix(tilt, 2.85 * bump(COBBLES_BUMP, scaled(spot, COBBLES_SCALE)), worn);
				}
				if (rocky > 0.01) {
					tilt = mix(tilt, 3.3 * bump(CLIFF_BUMP, scaled(spot, CLIFF_SCALE)), rocky);
				}
				if (icy > 0.01) {
					vec3 ice = (canopy.gbr - 0.5) * 0.21
						+ bump(SAND_BUMP, scaled(spot, FROST_SCALE));
					tilt = mix(tilt, ice, icy);
				}
			} else if (bare > 0.01) {
				tilt = mix(tilt, 3.5 * bump(ROCK_BUMP, scaled(spot, ROCK_SCALE)), bare);
			}
			if (sandy > 0.01) {
				vec3 ripple = mix(3.0, 1.2, soaked) * bump(SAND_BUMP, scaled(spot, SAND_SCALE));
				tilt = mix(tilt, ripple, sandy);
			}
			normal = normalize(normal + close * (tilt - normal * dot(normal, tilt)));
		}
	}

	// Weather reaches only as far as the weather around the viewer does, and not under water.
	float nearby = (1.0 - smoothstep(48.0, 113.0, range)) * smoothstep(-0.04, 0.17, height);
	nearby *= 1.0 - bank;
	float flatness = 1.0 - smoothstep(0.08, 0.5, slope);
	float film = max(ground_wetness, local_rain * (0.8 + 0.2 * rocky)) * nearby;
	float flood = (ground_wetness - 0.5) * 0.6 + 0.16;
	float pool = flatness * nearby * smoothstep(0.0, 0.04, flood - basin);
	normal = normalize(mix(normal, up, pool));
	float splash = pool * local_rain * (1.0 - smoothstep(6.0, 18.0, range));
	if (splash > 0.001 && ground_quality > 0) {
		vec3 rings = lifted(ripples(flattened(planet_position, weights) * 4.0, TIME), weights);
		normal = normalize(normal + (rings - up * dot(up, rings)) * splash * 0.35);
	}
	light *= (1.0 - 0.43 * film) * (1.0 - 0.72 * pool);

	// Snow lies first on flat ground and in hollows, last on steep rock, with a ragged edge.
	float needed = 0.35 + 0.75 * smoothstep(0.2, 1.0, slope) + 1.1 * (hollow - 0.5) + 0.25 * pool;
	needed = max(needed, 0.06);
	float lying = smoothstep(needed - 0.05, needed + 0.05, ground_snow) * nearby;
	float deep = clamp((ground_snow - needed) * 3.0, 0.0, 1.0) * lying;
	if (ground_snow > 0.0) {
		vec3 drift = grain(at * 0.26 + 3.7, weights).rgb + grain(at * 1.3 + 9.1, weights).gbr;
		drift = (drift - 1.0) * 0.3;
		vec3 soft = normalize(mix(normal, up, 0.55) + drift - up * dot(up, drift));
		normal = normalize(mix(normal, soft, lying * (0.5 + 0.5 * deep)));
	}
	vec3 snow = display_decode(snow_color) * (0.8 + 0.2 * hollow);
	light = mix(light, snow, lying * (0.72 + 0.28 * deep));
	float damp = max(shore, film);

	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normal, 0.0)).xyz);
	// Far from the eye nothing was added, and the map's colour goes out exactly as it came.
	vec3 shown = colour;
	if (close > 0.001 || nearby > 0.0) {
		shown = display_encode(light);
	}
	ALBEDO = from_display(shown);
	float gloss = mix(0.92, mix(0.48, 0.34, sandy * close), damp);
	gloss = mix(gloss, 0.06, pool) - 0.19 * local_rain * nearby * rocky;
	gloss = mix(gloss, mix(0.73, 0.34, smoothstep(0.15, 0.8, slope)), pack * icy);
	ROUGHNESS = mix(gloss, 0.8, lying);
	SPECULAR = mix(mix(mix(0.18, 0.39, damp), 0.6, pool), 0.25, lying);
	EMISSION = from_display(shown * shade_emission);
#ifdef PLANET_LAMPS_ON
	EMISSION = lamps_over(EMISSION, VERTEX, NORMAL, VIEW, INV_VIEW_MATRIX, ALBEDO, SPECULAR,
		ROUGHNESS, METALLIC);
#endif
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	web_f0 = frame_f0(SPECULAR, ALBEDO, METALLIC);
	web_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION += frame_reflection(web_f0, METALLIC, ROUGHNESS, NORMAL, VIEW,
		mat3(INV_VIEW_MATRIX), vec4(0.0));
	RADIANCE = frame_radiance(vec4(0.0));
	// The engine lays its own fog over the surface; what that differs by is added as light.
	vec3 owed;
	web_fog = frame_fog_under_engine(VERTEX, mat3(INV_VIEW_MATRIX), owed);
	EMISSION += owed;
	web_known = frame_known(ALBEDO, EMISSION, METALLIC);
#endif
}

#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
// The web adds its shadowed sun after encoding; the renderers that sum light linearly add
// each light here as the web's frame does.
void light() {
	vec3 shining = LIGHT_COLOR;
	bool is_encoded = frame_is_encoded(LIGHT, LIGHT_IS_DIRECTIONAL, mat3(INV_VIEW_MATRIX), web_at,
		shining);
	vec3 diffuse;
	vec3 shine;
	frame_brdf(NORMAL, LIGHT, VIEW, shining * ATTENUATION, web_f0, ROUGHNESS, METALLIC,
		SPECULAR_AMOUNT, diffuse, shine);
	vec3 tint = ALBEDO * (1.0 - METALLIC);
	frame_add_light(diffuse * tint + shine, is_encoded, tint, web_known, web_fog,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
#endif
