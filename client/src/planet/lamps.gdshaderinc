// The light of every lamp in reach of a surface, from the texture lamps.gd keeps.
#ifndef PLANET_LAMPS
#define PLANET_LAMPS

// Include after display.gdshaderinc. A shader may define LAMPS_LAMBERT for Lambert's diffuse
// light in place of Burley's, LAMPS_NO_SPECULAR for none, or LAMP_SHINE for its own of both.
uniform highp sampler2D lamp_data : hint_default_black, filter_nearest, repeat_disable;
// The scene to the planet's frame, in the planet's metres: the lamps stand in that frame.
global uniform mat4 lamps_from_scene;
// How many lamps the texture holds, the side of a cell in metres, and whether lamps fade.
global uniform vec4 lamps_about;

// The texture's rows, as lamps.gd lays them out.
const int LAMP_WIDTH = 256;
const int LAMP_FIRST = 256;
const int LAMP_CELL_ROW = 128;
const int LAMP_LIST_ROW = 384;
const int LAMP_BIAS = 512;
const int LAMP_PROBES = 32;

vec4 lamp_texel(int index, int row) {
	return texelFetch(lamp_data, ivec2(index % LAMP_WIDTH, row + index / LAMP_WIDTH), 0);
}

float lamp_fresnel(float u) {
	float m = 1.0 - u;
	float m2 = m * m;
	return m2 * m2 * m;
}

// One lamp's light off a surface as the Compatibility renderer works it out: diffuse light
// times albedo, and specular light. light is the lamp's light where it lands.
vec3 lamp_shine(vec3 n, vec3 l, vec3 v, vec3 light, vec3 albedo, vec3 f0, float roughness,
		float metallic, float specular_amount) {
	float nl = max(min(dot(n, l), 1.0), 0.0);
	float nv = max(dot(n, v), 1e-4);
	vec3 h = normalize(v + l);
	float lh = clamp(dot(l, h), 0.0, 1.0);
	vec3 shine = vec3(0.0);
	if (metallic < 1.0) {
#ifdef LAMPS_LAMBERT
		float diffuse = nl / PI;
#else
		float fd90 = 2.0 * lh * lh * roughness - 0.5;
		float diffuse = (1.0 + fd90 * lamp_fresnel(nv)) * (1.0 + fd90 * lamp_fresnel(nl))
			* nl / PI;
#endif
		shine = light * diffuse * albedo * (1.0 - metallic);
	}
#ifndef LAMPS_NO_SPECULAR
	// The engine keeps a surface this rough at least, for its specular light alone.
	float alpha = clamp(roughness, 0.045, 1.0);
	alpha *= alpha;
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float a = nh * alpha;
	float k = alpha / (1.0 - nh * nh + a * a);
	float d = k * k / PI;
	float g = 0.5 / mix(2.0 * nl * nv, nl + nv, alpha);
	vec3 f = f0 + (clamp(50.0 * f0.g, 0.0, 1.0) - f0) * lamp_fresnel(lh);
	shine += nl * d * g * f * light * specular_amount;
#endif
	return shine;
}

#ifndef LAMP_SHINE
#define LAMP_SHINE lamp_shine
#endif

// The light every lamp in reach throws off a point of view space, in linear light. normal and
// view are of view space too; albedo is linear.
vec3 lamps_light(vec3 vertex, vec3 normal, vec3 view, mat4 inv_view, vec3 albedo, float specular,
		float roughness, float metallic) {
	vec4 head = lamps_about;
	if (head.x < 0.5) {
		return vec3(0.0);
	}
	mat3 turn = mat3(lamps_from_scene);
	vec3 at = (lamps_from_scene * (inv_view * vec4(vertex, 1.0))).xyz;
	ivec3 cell = ivec3(floor(at / head.y)) + LAMP_BIAS;
	uint slot = ((uint(cell.x) * 73856093u) ^ (uint(cell.y) * 19349663u)
		^ (uint(cell.z) * 83492791u)) & 65535u;
	vec2 wanted = vec2(float(cell.x + cell.y * 1024), float(cell.z));
	vec4 found = vec4(0.0);
	for (int i = 0; i < LAMP_PROBES; i++) {
		found = lamp_texel(int(slot), LAMP_CELL_ROW);
		if (found.a < 0.5 || found.rg == wanted) {
			break;
		}
		found = vec4(0.0);
		slot = (slot + 1u) & 65535u;
	}
	int count = int(found.a);
	if (count == 0) {
		return vec3(0.0);
	}
	vec3 n = normalize(turn * (mat3(inv_view) * normal));
	vec3 v = normalize(turn * (mat3(inv_view) * view));
	vec3 f0 = mix(vec3(0.16 * specular * specular), albedo, metallic);
	int first = int(found.b);
	vec3 eye = (lamps_from_scene * inv_view[3]).xyz;
	vec3 sum = vec3(0.0);
	// One plain loop with no way out of it but its end: a renderer that cannot leave a loop
	// early then does no more than this.
	vec4 four = vec4(0.0);
	for (int i = 0; i < count; i++) {
		int part = i & 3;
		if (part == 0) {
			four = lamp_texel((first + i) / 4, LAMP_LIST_ROW);
		}
		int lamp = LAMP_FIRST + int(four[part]) * 3;
		vec4 place = lamp_texel(lamp, 0);
		vec3 toward = place.xyz - at;
		// A lamp out of reach, or behind the surface, gives it no light at all.
		if (dot(toward, toward) < place.w * place.w && dot(n, toward) > 0.0) {
			float away = length(toward);
			// How shiny the lamp is, then where it begins to fade from the viewer and over
			// how far: the engine's own fade, where lamps are lit near the viewer only.
			vec4 more = lamp_texel(lamp + 2, 0);
			float fade = 1.0;
			float far = distance(place.xyz, eye) - more.y;
			if (head.z > 0.5 && far > 0.0) {
				fade = clamp(1.0 - far / more.z, 0.0, 1.0);
				fade = fade * fade * (3.0 - 2.0 * fade);
			}
			vec4 light = lamp_texel(lamp + 1, 0);
			// The engine's own fall of light with distance, to nothing at the lamp's reach.
			float near = away / place.w;
			near *= near;
			near *= near;
			near = max(1.0 - near, 0.0);
			near *= near;
			vec3 landing = light.rgb * (fade * near * pow(max(away, 0.0001), -light.a));
			sum += LAMP_SHINE(n, toward / max(away, 1e-6), v, landing, albedo, f0, roughness,
				metallic, more.x);
		}
	}
	return sum;
}

// What EMISSION holds once the lamps' light is added to it, where albedo and emission are held
// as the renderer takes them: see display.gdshaderinc.
vec3 lamps_over(vec3 emission, vec3 vertex, vec3 normal, vec3 view, mat4 inv_view, vec3 albedo,
		float specular, float roughness, float metallic) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 light = lamps_light(vertex, normal, view, inv_view, display_decode(albedo), specular,
		roughness, metallic);
	if (light == vec3(0.0)) {
		return emission;
	}
	return display_encode(display_decode(emission) + light);
#else
	return emission + lamps_light(vertex, normal, view, inv_view, albedo, specular, roughness,
		metallic);
#endif
}
#endif
