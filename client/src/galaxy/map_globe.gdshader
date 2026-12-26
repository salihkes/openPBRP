// The Earth globe: an equirectangular chart, longitude 0 at its centre column, lit by the Sun.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D chart : source_color, repeat_enable, filter_linear_mipmap;
uniform bool has_chart = false;
uniform vec3 tint : source_color = vec3(0.3, 0.5, 0.8);
uniform vec3 haze : source_color = vec3(0.5, 0.7, 1.0);
// Unit vector from the globe to the Sun, in world axes.
uniform vec3 sun = vec3(1.0, 0.0, 0.0);
varying vec3 local;
varying vec3 outward;

void vertex() {
	local = NORMAL;
	outward = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(local);
	vec3 land = tint;
	if (has_chart) {
		vec2 uv = vec2(0.5 + atan(n.x, n.z) / TAU, 0.5 - asin(clamp(n.y, -1.0, 1.0)) / PI);
		// The longitude seam must not pick the smallest mip level.
		vec2 dx = dFdx(uv);
		vec2 dy = dFdy(uv);
		dx.x -= round(dx.x);
		dy.x -= round(dy.x);
		land = textureGrad(chart, uv, dx, dy).rgb;
	}
	float incidence = dot(normalize(outward), sun);
	float rim = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec3 pigment = land * (0.22 + 0.7 * smoothstep(-0.12, 0.3, incidence));
	float scattering = 0.05 + 0.3 * smoothstep(-0.6, 0.5, incidence);
	pigment += haze * scattering * pow(rim, 2.6);
	ALBEDO = pigment;
}
