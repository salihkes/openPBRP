// The map of the highest solid thing over each spot around the viewer, as roof_map.gd draws it.

// Heights above roof_origin over a square roof_span metres wide; a span of 0 means no map.
uniform highp sampler2D roofs : filter_nearest, repeat_disable;
uniform vec3 roof_origin;
uniform vec3 roof_east = vec3(1.0, 0.0, 0.0);
uniform vec3 roof_north = vec3(0.0, 0.0, 1.0);
uniform vec3 roof_up = vec3(0.0, 1.0, 0.0);
uniform float roof_span = 0.0;

// Where a place relative to roof_origin lies on the map: 0 to 1 each way, beyond that off it.
vec2 roof_spot(vec3 from) {
	return vec2(dot(from, roof_east), dot(from, roof_north)) / max(roof_span, 1.0) + 0.5;
}

bool is_on_roof_map(vec2 spot) {
	return roof_span > 0.0 && spot == clamp(spot, 0.0, 1.0);
}

float roof_height(ivec2 cell) {
	return texelFetch(roofs, clamp(cell, ivec2(0), textureSize(roofs, 0) - 1), 0).r;
}

// True when something solid stands more than a clearance in metres above a point.
bool is_roofed(vec3 point, float clearance) {
	vec3 from = point - roof_origin;
	vec2 spot = roof_spot(from);
	if (!is_on_roof_map(spot)) { return false; }
	return roof_height(ivec2(spot * vec2(textureSize(roofs, 0)))) > dot(from, roof_up) + clearance;
}
