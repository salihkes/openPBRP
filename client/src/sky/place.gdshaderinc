// Where the planet sits in the scene, as place.gd tells each material; by default its origin.
#ifndef PLANET_PLACE
#define PLANET_PLACE

uniform mat4 world_from_planet = mat4(1.0);
uniform mat4 planet_from_world = mat4(1.0);
// Scene units to one metre of the planet.
uniform float planet_unit = 1.0;

// A point of the scene in the planet's frame.
vec3 to_planet(vec3 world_point) {
	return (planet_from_world * vec4(world_point, 1.0)).xyz;
}

// A direction of the scene in the planet's frame, keeping its length.
vec3 turn_to_planet(vec3 world_direction) {
	return mat3(planet_from_world) * world_direction * planet_unit;
}

// A point of the planet's frame in the scene.
vec3 to_world(vec3 planet_point) {
	return (world_from_planet * vec4(planet_point, 1.0)).xyz;
}

// A direction of the planet's frame in the scene, keeping its length.
vec3 turn_to_world(vec3 planet_direction) {
	return mat3(world_from_planet) * planet_direction / planet_unit;
}
#endif
