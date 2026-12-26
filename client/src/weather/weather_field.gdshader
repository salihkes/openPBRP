// Cloud cover, condensed water, precipitation and storm strength as a longitude-latitude chart.
shader_type canvas_item;
render_mode blend_disabled;

uniform vec4 modes[12];
uniform vec4 climate = vec4(0.35, 0.0, 1.0, 1.0);

void fragment() {
	float lon = TAU * (UV.x - 0.5);
	float lat = PI * (0.5 - UV.y);
	vec3 up = vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
	// The same waves as weather_field.gd; a test holds the two together.
	float pressure = 0.0;
	for (int i = 0; i < 12; i++) {
		float weight = i < 4 ? 0.129 : (i < 8 ? 0.081 : 0.05);
		pressure += sin(dot(up, modes[i].xyz) + modes[i].w) * weight;
	}
	float humid = climate.x + pressure;
	float cover = 0.035 + 0.96 * smoothstep(0.055, 0.735, humid);
	float mass = 0.10 + 0.89 * smoothstep(0.20, 0.90, humid);
	float precip = smoothstep(0.565, 0.86, humid) * climate.z;
	float storm = smoothstep(0.746, 1.01, humid) * climate.z;
	COLOR = vec4(cover, mass, precip, storm);
}
