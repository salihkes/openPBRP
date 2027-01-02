// The Compatibility renderer's frame for the renderers that keep light linear: see web_frame.gd.
#ifndef WEB_FRAME
#define WEB_FRAME
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY

// Include after display.gdshaderinc. Nothing here is compiled for the Compatibility renderer.
// One row that the sky shown keeps up to date; black, for nothing known, without one.
#ifdef WEB_FRAME_EVERYWHERE
// Another game's shader, whose materials nobody here is handed: the row comes to all at once.
global uniform sampler2D web_frame_everywhere;
#define web_frame web_frame_everywhere
#else
uniform sampler2D web_frame : hint_default_black, filter_nearest, repeat_disable;
#endif

// The row's columns, as web_frame.gd names them.
const int FRAME_HEAD = 0;
const int FRAME_AMBIENT = 1;
const int FRAME_SUN_WAY = 2;
const int FRAME_SUN_LIGHT = 3;
const int FRAME_FOG = 4;
const int FRAME_MOON_WAY = 5;
const int FRAME_MOON_LIGHT = 6;
const int FRAME_SKY_UP = 7;
const int FRAME_ZENITH = 8;
const int FRAME_HORIZON = 9;
const int FRAME_GROUND = 10;
const int FRAME_SUN_GLOW = 11;
const int FRAME_SUN_FITTED = 12;
// The first of the places where lamps that cast shadows stand, and how many places there are.
const int FRAME_LAMPS = 13;
const int FRAME_LAMP_PLACES = 8;
const float FRAME_TINY = 1e-4;
const float FRAME_COLUMNS = 24.0;

vec4 frame_value(int column) {
	return texelFetch(web_frame, ivec2(column, 0), 0);
}

// The head's x is what the frame holds: 0 nothing known, 1 exposed light, 2 tone-mapped light.
// y is the exposure, z the tone curve's white, w 1 while the sun is added after encoding.
bool frame_is_known(vec4 head) {
	return head.x > 0.5;
}

vec3 frame_filmic_curve(vec3 x) {
	return (x * (0.88 * x + 0.06) + 0.002) / (x * (0.88 * x + 0.6) + 0.06) - 0.0333333333;
}

vec3 frame_filmic_inverse(vec3 tone, float white) {
	vec3 r = tone * frame_filmic_curve(vec3(white)) + 0.0333333333;
	vec3 a = min(0.88 * (r - 1.0), vec3(-1e-6));
	vec3 b = 0.6 * (r - 0.1);
	vec3 c = 0.2 * (r * 0.3 - 0.01);
	return (-b - sqrt(max(b * b - 4.0 * a * c, vec3(0.0)))) / (2.0 * a);
}

// The most a channel of the frame holds.
float frame_cap(vec4 head) {
	return head.x > 1.5 ? 1.0 : 4.0;
}

// Linear light to the value the web's frame holds for it.
vec3 frame_encode(vec3 light, vec4 head) {
	vec3 x = max(light, vec3(0.0)) * head.y;
	if (head.x > 1.5) {
		x = frame_filmic_curve(min(x, vec3(head.z))) / frame_filmic_curve(vec3(head.z));
	}
	return max(1.055 * pow(x, vec3(0.416666667)) - 0.055, vec3(0.0));
}

vec3 frame_decode(vec3 held, vec4 head) {
	vec3 x = pow((max(held, vec3(0.0)) + 0.055) / 1.055, vec3(2.4)) * step(vec3(1e-7), held);
	if (head.x > 1.5) {
		x = frame_filmic_inverse(min(x, vec3(1.0)), head.z);
	}
	return x / max(head.y, FRAME_TINY);
}

// What a blended pass shows, as it writes it. From web_frame_start.gdshader on the frame holds
// what the web's holds, so plain blending lands where the web's does.
vec3 frame_show(vec3 light) {
	vec4 head = frame_value(FRAME_HEAD);
	if (!frame_is_known(head)) {
		return light;
	}
	return min(frame_encode(light, head), vec3(frame_cap(head)));
}

// Fog as the web has it: rgb its colour, a how much of it lies before a point of view space.
vec4 frame_fog(vec3 vertex, mat3 to_scene) {
	vec4 fog = frame_value(FRAME_FOG);
	float scatter = frame_value(FRAME_AMBIENT).a;
	vec3 color = fog.rgb;
	if (scatter > 0.001) {
		vec3 toward = to_scene * normalize(vertex);
		float sun = pow(max(dot(toward, frame_value(FRAME_SUN_WAY).xyz), 0.0), 8.0);
		float moon = pow(max(dot(toward, frame_value(FRAME_MOON_WAY).xyz), 0.0), 8.0);
		color += (frame_value(FRAME_SUN_LIGHT).rgb * sun
			+ frame_value(FRAME_MOON_LIGHT).rgb * moon) * scatter;
	}
	return vec4(color, 1.0 - exp(min(0.0, -length(vertex) * fog.a)));
}

// The colour of the fog the engine itself lays over a point of view space. It is the web's
// fog but for its glow toward the sun, which the engine takes from the sun it is given.
vec3 frame_engine_fog(vec3 vertex, mat3 to_scene) {
	vec4 fitted = frame_value(FRAME_SUN_FITTED);
	vec3 color = frame_value(FRAME_FOG).rgb;
	if (fitted.a > 0.001) {
		vec3 toward = to_scene * normalize(vertex);
		float sun = pow(max(dot(toward, frame_value(FRAME_SUN_WAY).xyz), 0.0), 8.0);
		float moon = pow(max(dot(toward, frame_value(FRAME_MOON_WAY).xyz), 0.0), 8.0);
		color += (fitted.rgb * sun + frame_value(FRAME_MOON_LIGHT).rgb * moon) * fitted.a;
	}
	return color;
}

// The engine's fog over an opaque surface, and through owed the light the surface adds to its
// own so that under that fog it shows as under the web's. With nothing known, none is owed.
vec4 frame_fog_under_engine(vec3 vertex, mat3 to_scene, out vec3 owed) {
	vec4 web = frame_fog(vertex, to_scene);
	vec3 engine = frame_engine_fog(vertex, to_scene);
	owed = (web.rgb - engine) * web.a / max(1.0 - web.a, FRAME_TINY);
	return vec4(engine, web.a);
}

// What a surface among the blended passes gives the engine for the frame to hold a value
// once the engine has laid its own fog, of an amount, over it.
vec3 frame_under_fog(vec3 held, vec3 vertex, mat3 to_scene, float amount) {
	return (held - frame_engine_fog(vertex, to_scene) * amount) / max(1.0 - amount, FRAME_TINY);
}

// What a blended pass that the engine fogs writes to show its light under the web's fog.
vec3 frame_show_fogged(vec3 light, vec3 vertex, mat3 to_scene) {
	if (!frame_is_known(frame_value(FRAME_HEAD))) {
		return light;
	}
	vec4 web = frame_fog(vertex, to_scene);
	return frame_under_fog(frame_show(mix(light, web.rgb, web.a)), vertex, to_scene, web.a);
}

// The sky a surface reflects, as the engine is to take it: none where the frame is known and
// the surface has added the web's own, the engine's or the surface's own otherwise.
vec4 frame_radiance(vec4 own) {
	return frame_is_known(frame_value(FRAME_HEAD)) ? vec4(0.0, 0.0, 0.0, 1.0) : own;
}

// True for the sun while the web adds it after encoding; its light is then the web's, as the
// light given here is fitted for surfaces that sum it plainly.
bool frame_is_sun(vec3 toward, bool is_directional, mat3 to_scene, inout vec3 light) {
	if (!is_directional || frame_value(FRAME_HEAD).w < 0.5) {
		return false;
	}
	if (dot(to_scene * toward, frame_value(FRAME_SUN_WAY).xyz) < 0.99999) {
		return false;
	}
	light = frame_value(FRAME_SUN_LIGHT).rgb;
	return true;
}

// True for a light the web adds after encoding: the sun while it casts shadows, and each lamp
// that does, known by where it stands from a point of the scene. The sun's light is then the web's.
bool frame_is_encoded(vec3 toward, bool is_directional, mat3 to_scene, vec3 at, inout vec3 light) {
	if (is_directional) {
		return frame_is_sun(toward, is_directional, to_scene, light);
	}
	vec3 way = to_scene * toward;
	for (int i = 0; i < FRAME_LAMP_PLACES; i++) {
		vec4 lamp = frame_value(FRAME_LAMPS + i);
		if (lamp.w < 0.5) {
			return false;
		}
		if (dot(way, normalize(lamp.xyz - at)) > 0.99999) {
			return true;
		}
	}
	return false;
}

#ifdef WEB_FRAME_LIGHT
// From fragment() to light(): what the engine adds besides direct light, the fog, the
// reflectance at normal incidence, and where in the scene the surface is.
varying vec3 web_at;
varying vec3 web_known;
varying vec4 web_fog;
varying vec3 web_f0;
#ifdef WEB_FRAME_LAID
// For a blended surface: what it writes before any light, and its own albedo, which ALBEDO
// gives up so the engine adds nothing of its own.
varying vec3 web_laid;
varying vec3 web_albedo;
#endif

vec3 frame_f0(float specular, vec3 albedo, float metallic) {
	return mix(vec3(0.16 * specular * specular), albedo, metallic);
}

// A blurred layer of the reflected sky at a height from -1 to 1: see web_frame.gd.
vec4 frame_sky_row(int row, float height) {
	float x = clamp((height * 0.5 + 0.5) * FRAME_COLUMNS - 0.5, 0.0, FRAME_COLUMNS - 1.0);
	int column = int(x);
	return mix(texelFetch(web_frame, ivec2(column, row), 0),
		texelFetch(web_frame, ivec2(min(column + 1, int(FRAME_COLUMNS) - 1), row), 0), fract(x));
}

// The sky the Compatibility renderer reflects toward a direction of the scene. It keeps the
// sky of sky_radiance.gdshader exposed, tone-mapped and encoded, in layers blurred more and more.
vec3 frame_sky(vec3 toward, float roughness) {
	vec4 up = frame_value(FRAME_SKY_UP);
	float white = frame_value(FRAME_HEAD).z;
	float height = dot(toward, up.xyz);
	float to_sun = dot(toward, frame_value(FRAME_SUN_WAY).xyz);
	vec3 horizon = frame_value(FRAME_HORIZON).rgb;
	vec3 glow = frame_value(FRAME_SUN_GLOW).rgb;
	vec3 sharp = height > 0.0 ? mix(horizon, frame_value(FRAME_ZENITH).rgb, sqrt(height))
		: mix(horizon, frame_value(FRAME_GROUND).rgb, smoothstep(0.0, 0.18, -height));
	sharp += glow * pow(max(to_sun, 0.0), 48.0) * step(0.0, height);
	float level = sqrt(roughness) * 5.0;
	int below = int(level);
	vec3 layers[2];
	for (int i = 0; i < 2; i++) {
		int layer = min(below + i, 5);
		vec3 drawn = sharp;
		if (layer > 1) {
			drawn = frame_sky_row(layer - 1, height).rgb
				+ glow * frame_sky_row(layer - 1, to_sun).a;
		}
		vec3 kept = frame_filmic_curve(display_decode(drawn) * up.a)
			/ frame_filmic_curve(vec3(max(white, 1.0)));
		layers[i] = clamp(1.055 * pow(max(kept, vec3(0.0)), vec3(0.416666667)) - 0.055, 0.0, 1.0);
	}
	return display_decode(mix(layers[0], layers[1], fract(level)));
}

// The sky's reflection off a lit surface as the Compatibility renderer works it out. Where a
// shader draws its own reflection, radiance holds it and how far it replaces the sky's.
vec3 frame_reflection(vec3 f0, float metallic, float roughness, vec3 normal, vec3 view,
		mat3 to_scene, vec4 radiance) {
	float facing = clamp(dot(normal, view), 0.0, 1.0);
	vec3 mirrored = mix(reflect(-view, normal), normal, roughness * roughness);
	float horizon = min(1.0 + dot(mirrored, normal), 1.0);
	vec3 sky = frame_sky(normalize(to_scene * mirrored), roughness) * horizon * horizon;
	sky = mix(sky, radiance.rgb, radiance.a);
	float open = min(dot(frame_value(FRAME_AMBIENT).rgb, vec3(0.3, 0.59, 0.11)) * 8.0, 1.0);
	sky *= max(min((1.0 - roughness) * metallic * open * 10.0, 1.0), open);
	vec4 r = roughness * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
	float a004 = min(r.x * r.x, exp2(-9.28 * facing)) * r.x + r.y;
	vec2 env = vec2(-1.04, 1.04) * a004 + r.zw;
	return sky * (env.x * f0 + env.y * clamp(50.0 * f0.g, metallic, 1.0));
}

// What the renderer adds to a lit surface besides direct light: its emission, which here
// holds the sky's reflection too, and ambient light.
vec3 frame_known(vec3 albedo, vec3 emission, float metallic) {
	return emission + frame_value(FRAME_AMBIENT).rgb * albedo * (1.0 - metallic);
}

float frame_fresnel(float u) {
	float m = 1.0 - u;
	float m2 = m * m;
	return m2 * m2 * m;
}

// One light's diffuse and specular light as the Compatibility renderer works them out, for
// Burley diffuse (Lambert with WEB_FRAME_LAMBERT) and GGX specular. light holds its shadow.
void frame_brdf(vec3 n, vec3 l, vec3 v, vec3 light, vec3 f0, float roughness, float metallic,
		float specular_amount, out vec3 diffuse, out vec3 specular) {
	float nl = max(min(dot(n, l), 1.0), 0.0);
	float nv = max(dot(n, v), 1e-4);
	vec3 h = normalize(v + l);
	float lh = clamp(dot(l, h), 0.0, 1.0);
	diffuse = vec3(0.0);
	specular = vec3(0.0);
	if (metallic < 1.0) {
#ifdef WEB_FRAME_LAMBERT
		diffuse = light * (nl / PI);
#else
		float fd90 = 2.0 * lh * lh * roughness - 0.5;
		float fd = (1.0 + fd90 * frame_fresnel(nv)) * (1.0 + fd90 * frame_fresnel(nl));
		diffuse = light * (fd * nl / PI);
#endif
	}
#ifndef WEB_FRAME_NO_SPECULAR
	if (roughness > 0.0) {
		float alpha = roughness * roughness;
		float nh = clamp(dot(n, h), 0.0, 1.0);
		float a = nh * alpha;
		float k = alpha / (1.0 - nh * nh + a * a);
		float d = k * k / PI;
		float g = 0.5 / mix(2.0 * nl * nv, nl + nv, alpha);
		vec3 f = f0 + (clamp(50.0 * f0.g, 0.0, 1.0) - f0) * frame_fresnel(lh);
		specular = nl * d * g * f * light * specular_amount;
	}
#endif
}

// Adds one light to an opaque surface as the web's frame sums it: gain to the surface's own
// light, with tint what the engine multiplies diffuse_light by, which keeps the encoded sum.
void frame_add_light(vec3 gain, bool is_encoded, vec3 tint, vec3 known, vec4 fog,
		inout vec3 diffuse_light, inout vec3 specular_light) {
	vec4 head = frame_value(FRAME_HEAD);
	if (!frame_is_known(head) || (!is_encoded && diffuse_light == vec3(0.0))) {
		specular_light += gain;
		return;
	}
	float clear = max(1.0 - fog.a, FRAME_TINY);
	vec3 veil = fog.rgb * fog.a;
	vec3 encoded = diffuse_light;
	vec3 base = known + specular_light;
	if (encoded != vec3(0.0)) {
		vec3 shown = known + encoded * tint + specular_light;
		vec3 held = frame_encode(shown * clear + veil, head) - encoded;
		base = (frame_decode(held, head) - veil) / clear;
	}
	if (is_encoded) {
		encoded += frame_encode(gain * clear, head);
	} else {
		base += gain;
	}
	vec3 summed = min(frame_encode(base * clear + veil, head) + encoded, vec3(frame_cap(head)));
	diffuse_light = encoded;
	specular_light = (frame_decode(summed, head) - veil) / clear - known - encoded * tint;
}

#ifdef WEB_FRAME_LAID
// What a blended lit surface writes before any light: its own light, fogged, as the frame holds it.
vec3 frame_laid(vec3 known, vec4 fog) {
	return frame_show(mix(known, fog.rgb, fog.a));
}

// Adds one light to a blended surface, which writes what the web's frame holds. stash is
// diffuse_light, which the engine multiplies by an ALBEDO of nothing: it keeps the encoded sum.
void frame_lay_light(vec3 gain, bool is_encoded, vec4 fog, vec3 laid, inout vec3 stash,
		inout vec3 specular_light) {
	vec4 head = frame_value(FRAME_HEAD);
	if (!frame_is_known(head)) {
		specular_light += gain;
		return;
	}
	// The engine lays its fog over what is added here, so each addition is given that much more.
	float clear = max(1.0 - fog.a, FRAME_TINY);
	if (is_encoded) {
		vec3 more = frame_encode(gain * clear, head);
		stash += more;
		specular_light += more / clear;
		return;
	}
	vec3 held = laid + specular_light * clear - stash;
	specular_light += (frame_encode(frame_decode(held, head) + gain * clear, head) - held) / clear;
}
#endif
#endif

#endif
#endif
