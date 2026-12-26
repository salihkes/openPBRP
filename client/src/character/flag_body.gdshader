// The countryball's skin: its flag, lit like any matte surface.
shader_type spatial;

#include "flag_art.gdshaderinc"

void fragment() {
	ALBEDO = flag_art(UV).rgb;
	ROUGHNESS = 1.0;
}
