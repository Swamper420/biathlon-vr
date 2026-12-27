shader_type spatial;
// Every snow surface around the course: skied trail, rolled range, open country and the pond.
// Relief comes from tools/bake_snow.py. The snow itself is neutral white, all blue is skylight.
render_mode specular_disabled;
#include "res://scripts/haze.gdshaderinc"

// Slope in red and green, height in blue.
uniform sampler2D groomed_snow : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wild_snow : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
// R sun shadows of the forest, G lamp light, B old tracks.
uniform sampler2D land_map : repeat_disable, filter_linear, hint_default_black;
uniform vec4 land_rect = vec4(-110.0, -70.0, 220.0, 220.0);
uniform sampler2D sunlight : filter_linear_mipmap;
uniform vec3 shadow_map = vec3(1., 0., 0.);
uniform vec3 sun_direction = vec3(0., 1., 0.);
uniform vec3 lamp_color : source_color = vec3(1., .82, .60);
uniform float lamps = 0.;
uniform float sparkle = 1.;
// Off on standalone headsets: second layer of relief and the finest crystals.
uniform bool fine = true;
uniform float baked_shadow = .8;
uniform vec2 shadow_range = vec2(24., 32.);
uniform vec3 pond = vec3(4., 58., 9.);
// The arch, on the straight that the lap and the penalty loop share.
const vec2 GATE = vec2(20., 8.);

varying vec3 world;
varying vec3 surface;
varying float sunlit;
varying float ice;
varying float glint;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// One crystal per cell that mirrors the sun for a narrow range of views.
float crystals(vec2 p, vec3 half_way, float fw) {
	vec2 id = floor(p);
	float a = hash(id);
	float b = hash(id + 71.7);
	vec3 tilt = normalize(vec3(a - .5, .55, b - .5));
	float dot_shape = 1. - smoothstep(.03, .20, length(fract(p) - .5 - vec2(b - .5, a - .5) * .5));
	return dot_shape * smoothstep(.988, .998, dot(tilt, half_way)) * (1. - smoothstep(.35, .95, fw));
}

void vertex() {
	world = VERTEX;
	surface = NORMAL;
}

void fragment() {
	float far = length(VERTEX);
	vec3 n = normalize(surface);
	vec3 to_eye = CAMERA_POSITION_WORLD - world;
	to_eye /= max(length(to_eye), .001);

	float across = UV.x;
	float progress = UV.y;
	vec2 aside = normalize(UV2);
	// The loop peels off the lap: under the arch its snow is still the trail.
	if (COLOR.g > .5 && world.z < GATE.y + 4.99) {
		across = world.z - GATE.y;
		progress = world.x - GATE.x;
		aside = vec2(0., 1.);
	}
	float fw = max(fwidth(across), .0005);
	float patches = texture(grain, world.xz * .013).r - .5;
	float drift = texture(grain, world.xz * .17).r - .5;
	// Loose snow creeps over the edge of the groomed trail.
	float groomed = smoothstep(-.10, .10, 4.95 + drift * .55 - abs(across));
	// The range is rolled in the same way, across the lanes.
	float inset = min(min(world.x + 16.5, 16.5 - world.x), min(-1.6 - world.z, world.z + 50.));
	float rolled = smoothstep(-.15, .15, inset + drift * .5);

	// Scanned wild snow at two scales.
	vec3 rough = texture(wild_snow, world.xz * .29).rgb;
	vec2 slope = (rough.xy - .5) * 1.5;
	float cavity = rough.z;
	if (fine) {
		vec3 broad = texture(wild_snow, world.zx * .047 + .3).rgb;
		slope += (broad.yx - .5) * 1.5;
		cavity = cavity * .6 + broad.z * .4;
	}
	float calm = COLOR.r * .45;
	slope *= 1. - calm;
	float albedo = .85 + .03 * patches;
	ice = 0.;

	float packed = max(groomed, rolled);
	if (packed > .001) {
		vec2 at = groomed > rolled ? vec2(across, progress) : world.xz + 1.3;
		vec2 u_axis = groomed > rolled ? aside : vec2(1., 0.);
		vec2 v_axis = vec2(-u_axis.y, u_axis.x);
		vec3 comb = texture(groomed_snow, at * .25).rgb;
		// Averaged relief looks smooth in the distance. The eye still sees its shading.
		vec2 cut = (comb.xy - .5) * 2.;
		vec2 ridge = u_axis * cut.x + v_axis * cut.y;
		// Skiers wear a duller, icier line into the middle of each lane.
		float line = exp(-pow((abs(across) - 3.2) / .8, 2.)) * groomed;
		albedo = mix(albedo, .77 + .035 * patches - .03 * line, packed);
		float hollow = comb.z;
		ice = line * .35;
		if (groomed > rolled) {
			// Two pairs of classic tracks, each groove 7 cm wide and 3 cm deep with straight walls.
			float groove = abs(abs(across) - 1.86) - .105;
			float inside = clamp((.036 - abs(groove)) / fw + .5, 0., 1.) * min(1., .072 / fw);
			float wall = clamp((.012 - abs(abs(groove) - .034)) / fw + .5, 0., 1.) * min(1., .024 / fw);
			float lean = sign(across) * sign(abs(across) - 1.86) * sign(groove);
			ridge = mix(ridge, u_axis * lean * 1.1, wall);
			ridge = mix(ridge, vec2(0.), inside * (1. - wall));
			hollow = mix(hollow, .12, inside);
			albedo = mix(albedo, .72, inside);
			ice = max(ice, inside * .8);
			// The pressed shoulder that the track setter leaves.
			float shoulder = smoothstep(.34, .28, abs(abs(across) - 1.86));
			ridge *= 1. - shoulder * .5 * (1. - wall);
		}
		slope = mix(slope, ridge, packed);
		cavity = mix(cavity, hollow, packed);
	}

	vec4 land = vec4(0.);
	vec2 map_uv = (world.xz - land_rect.xy) / land_rect.zw;
	land = texture(land_map, map_uv);
	vec2 rim = abs(map_uv - .5);
	land *= step(max(rim.x, rim.y), .5);
	// Old ski and snowshoe traces. B rises to one on their centreline.
	if (land.b > .02) {
		float trodden = smoothstep(.45, .75, land.b + drift * .3) * (1. - packed);
		albedo -= .05 * trodden;
		cavity = mix(cavity, .2 + .3 * rough.z, trodden);
		slope += (rough.yx - .5) * 1.4 * trodden;
	}
	// Outside the hand made map, the mountains and the measured forest cast the shadows.
	float shade = land.r;
	vec2 out_there = world.xz - vec2(0., 47.8);
	float r = length(out_there);
	if (r > 92.) {
		float open = dot(texture(sunlight, .5 + .5 * out_there / r * sqrt(r / 12500.)).rgb, shadow_map);
		shade = max(shade, (1. - open) * step(.5, dot(shadow_map, vec3(1.))) * smoothstep(92., 125., r));
	}
	sunlit = 1. - shade * baked_shadow * smoothstep(shadow_range.x, shadow_range.y, far);

	// Snow blown off the pond in places, with dark lake ice underneath.
	vec3 color = vec3(1., 1., .995) * albedo;
	float shore = pond.z - distance(world.xz, pond.xy);
	if (shore > -1.) {
		float frost = texture(grain, world.xz * .09).r + drift * .25;
		float clear = smoothstep(0., .4, shore - 1.2) * smoothstep(.50, .60, frost);
		float crack = 1. - smoothstep(.0, .012, abs(texture(grain, world.xz * .041).r - .5));
		color = mix(color, vec3(.035, .055, .06) + crack * .22, clear);
		slope *= 1. - clear;
		ice = max(ice, clear * 1.6);
		cavity = mix(cavity, 1., clear);
	}

	n = normalize(n - vec3(slope.x, 0., slope.y));
	ALBEDO = color;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	AO = mix(.62, 1., smoothstep(.0, .75, cavity));
	AO_LIGHT_AFFECT = .25;

	glint = 0.;
	if (sparkle > 0. && far < 14.) {
		vec3 half_way = normalize(sun_direction + to_eye);
		vec2 fp = fwidth(world.xz);
		float foot = max(fp.x, fp.y);
		glint = crystals(world.xz * 95., half_way, foot * 95.);
		if (fine) {
			glint += .8 * crystals(world.zx * 210. + 17.1, half_way, foot * 210.);
		}
		glint *= sparkle * (1. - smoothstep(7., 14., far)) * (1. - packed * .5);
	}
	// Floodlights of the arena are cooler than the lamps along the trail.
	vec3 bulb = mix(lamp_color, vec3(.86, .93, 1.), COLOR.r);
	EMISSION = color * bulb * land.g * lamps * (.25 + .75 * n.y) * .32;
	FOG = aerial(to_eye, far);
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float cast = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sunlit : 1.);
	// Light travels a few millimetres inside the snow and softens the edge of each shadow.
	float lit = max(0., (facing + .06) / 1.06);
	float mirror = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.), 60.);
	float graze = pow(1. - max(dot(NORMAL, VIEW), 0.), 4.);
	float sheen = mirror * (ice * 1.2 + graze * .5) * step(0., facing);
	DIFFUSE_LIGHT += (lit * cast) * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += (sheen + glint * 2.2 * step(0., facing)) * cast * LIGHT_COLOR / PI;
}
