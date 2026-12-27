// Lamplight after dark for everything that is not snow. Reads the same map of light pools as the
// snow, so a racer brightens exactly where the trail does. Costs one fetch, no light nodes.
// Set by alpine_scenery.gd.
global uniform sampler2D lamp_map : repeat_disable, filter_linear;
global uniform float lamp_power;
// Same area as MAP_RECT in alpine_scenery.gd.
const vec4 LAMP_RECT = vec4(-110., -70., 220., 220.);

// Light arriving at a surface, to be multiplied with its albedo.
vec3 lamplight(vec3 at, vec3 n) {
	if (lamp_power <= 0.) {
		return vec3(0.);
	}
	float pool = textureLod(lamp_map, (at.xz - LAMP_RECT.xy) / LAMP_RECT.zw, 0.).g;
	// The masts of the arena are cooler than the lamps along the trail.
	float arena = 1. - smoothstep(34., 48., distance(at.xz, vec2(0., -14.)));
	vec3 bulb = mix(vec3(1., .64, .32), vec3(.86, .93, 1.), arena);
	// From the masts behind the mats, from all other lamps, and back up from the snow.
	float key = max(dot(n, vec3(.30, .74, .60)), 0.);
	return bulb * pool * lamp_power * .32 * (.75 * key + .24 + .20 * n.y + .22 * max(-n.y, 0.));
}
