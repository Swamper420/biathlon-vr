shader_type spatial;
// Every snow surface: groomed trail, open country, frozen pond and peaks.
// Paint and grooming are drawn from trail coordinates and filtered by pixel
// footprint, so they lie in the snow and never crawl in the distance.
render_mode specular_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap, hint_default_black;
// R sun shadows of the forest, G lamp light, B old tracks.
uniform sampler2D land_map : repeat_disable, filter_linear, hint_default_black;
uniform vec4 land_rect = vec4(-110.0, -70.0, 220.0, 220.0);
uniform vec3 haze : source_color = vec3(.6, .75, .95);
uniform float haze_density = .0025;
uniform float mist = 0.;
uniform vec3 sun_direction = vec3(0., 1., 0.);
uniform vec3 glow : source_color = vec3(1., .9, .8);
uniform vec3 lamp_color : source_color = vec3(1., .82, .60);
uniform float lamps = 0.;
uniform float sparkle = 1.;
// Off on standalone headsets: ripples and the finest crystals.
uniform bool fine = true;
uniform float baked_shadow = .8;
uniform vec2 shadow_range = vec2(24., 32.);
uniform vec3 pond = vec3(4., 58., 9.);
// The arch, on the straight that the lap and the penalty loop share.
const vec2 GATE = vec2(20., 8.);

varying vec3 world;
varying vec3 surface;
varying float glint;
varying float sunlit;

const vec3 BLUE = vec3(.002, .065, .33);
const vec3 ORANGE = vec3(.72, .115, .0);

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Coverage of a line of the given half width by a pixel fw wide.
float stripe(float x, float half_width, float fw) {
	return clamp((half_width - abs(x)) / fw + .5, 0., 1.) * min(1., 2. * half_width / fw);
}

// Each cell holds one crystal with its own tilt. It lights up when it mirrors
// the sun to the midpoint between the eyes, so both eyes see the same glint.
float crystals(vec2 p, vec3 half_way, float fw) {
	vec2 id = floor(p);
	float a = hash(id);
	float b = hash(id + 71.7);
	vec3 tilt = normalize(vec3(a - .5, .62, b - .5));
	float dot_shape = 1. - smoothstep(.06, .24, length(fract(p) - .5 - vec2(b - .5, a - .5) * .5));
	return dot_shape * smoothstep(.985, .998, dot(tilt, half_way)) * (1. - smoothstep(.35, .95, fw));
}

void vertex() {
	world = VERTEX;
	surface = NORMAL;
}

void fragment() {
	float far = length(VERTEX);
	vec3 n = normalize(surface);
	vec3 facet = normalize(cross(dFdx(world), dFdy(world)));
	facet *= sign(dot(facet, CAMERA_POSITION_WORLD - world));
	float rocky = COLOR.b;
	n = normalize(mix(n, facet, rocky));
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - world);

	float across = UV.x;
	float progress = UV.y;
	vec2 aside = UV2;
	float on_loop = step(.5, COLOR.g);
	// The loop peels off the lap: under the arch its snow is still the trail.
	if (on_loop > .5 && world.z < GATE.y + 4.99) {
		on_loop = 0.;
		across = world.z - GATE.y;
		progress = world.x - GATE.x;
		aside = vec2(0., 1.);
	}
	float fw = max(fwidth(across), .0005);
	float groomed = clamp((5. - abs(across)) / fw + .5, 0., 1.);

	// Wind drift at two scales, stretched across the prevailing wind.
	vec2 broad = texture(relief, world.xz * .021).xy - .5;
	vec2 ripple = vec2(0.);
	if (fine) {
		ripple = texture(relief, (world.xz + broad * 5.) * vec2(.36, .13)).xy - .5;
	}
	float near_detail = 1. - smoothstep(12., 60., far);
	float wild = (1. - groomed) * (1. - COLOR.r * .55);
	vec2 bend = broad * (.45 + .9 * wild) + ripple * vec2(1., .6) * wild * near_detail * .8;
	float patches = texture(grain, world.xz * .012).r;

	vec3 snow = mix(vec3(.60, .71, .87), vec3(.76, .84, .93), smoothstep(.25, .7, patches));

	if (groomed > 0. && far < 130.) {
		vec2 outward = -normalize(aside);
		// Corduroy: 8 cm ribs that catch the light from the side.
		float ribs = across * 12.;
		float rib_fade = (1. - smoothstep(.2, .6, fw * 12.)) * groomed;
		float rib = cos(ribs * TAU);
		bend += outward * sin(ribs * TAU) * .30 * rib_fade;
		snow *= 1. + rib * .045 * rib_fade;
		// Joints between the passes of the groomer.
		snow *= 1. - .10 * stripe(abs(across) - 1.18, .025, fw) * groomed;
		// Classic tracks pressed into the corduroy.
		float set_track = abs(across) - 1.86;
		float groove = stripe(abs(set_track) - .125, .036, fw);
		float lip = stripe(abs(set_track) - .175, .02, fw);
		snow = mix(snow, vec3(.46, .63, .86), groove * .8);
		snow = mix(snow, vec3(.90, .95, 1.), lip * .45);
		// Food dye soaked into the surface: arrows and edge lines.
		float along = mod(progress - 2. * (1. - on_loop) + 2.5, 5.) - 2.5;
		float side = abs(across);
		float fa = max(fwidth(progress), .0005) + fw;
		float soak = (texture(grain, world.xz * .8).r - .5) * .10;
		float arrow = clamp((.95 - side * 1.9 + soak - along) / fa + .5, 0., 1.)
			* clamp((along - .12 + side * 1.55 + soak) / fa + .5, 0., 1.)
			* clamp((.50 - side) / fw + .5, 0., 1.);
		float lap = mix(400., 75., on_loop);
		arrow *= step(3.5, abs(progress)) * step(progress, lap - 3.5);
		float edge = stripe(side - 4.875 + soak * .2, .125, fw);
		// Open the edge line where the penalty loop leaves and returns.
		vec2 gate = world.xz - GATE;
		edge *= 1. - step(4., gate.y) * step(gate.y, 5.5) * step(7.4, abs(gate.x)) * step(abs(gate.x), 17.6) * (1. - on_loop);
		float dye = max(arrow, edge) * (.92 + rib * .06 * rib_fade);
		snow = mix(snow, mix(BLUE, ORANGE, on_loop), dye);
	}

	// The firing range is rolled flat in lanes that lead the eye downrange.
	float lane = (world.x + 16.5) / 5.5;
	float inset = min(min(world.x + 16.5, 16.5 - world.x), min(-1.6 - world.z, world.z + 50.));
	if (inset > -.2) {
		float fx = max(fwidth(world.x), .0005);
		float rolled = smoothstep(-.05, .05, inset);
		float rib = cos(world.x * 9. * TAU) * (1. - smoothstep(.2, .6, fx * 9.));
		bend.x += sin(world.x * 9. * TAU) * .22 * rolled * (1. - smoothstep(.2, .6, fx * 9.));
		snow *= 1. + rib * .035 * rolled;
		// The roller turned at every lane, so the nap alternates.
		snow *= 1. - .10 * rolled * step(1., mod(lane, 2.));
		float line = (fract(lane + .5) - .5) * 5.5;
		snow = mix(snow, BLUE, stripe(line, .05, fx) * rolled * .75);
		wild *= 1. - rolled;
	}

	vec4 land = vec4(0.);
	vec2 map_uv = (world.xz - land_rect.xy) / land_rect.zw;
	if (rocky < 1.) {
		land = texture(land_map, map_uv);
		// Old ski and snowshoe traces. B rises to one on their centreline.
		float away = 1. - land.b;
		float fp = max(fwidth(away), .002);
		float shown = step(.02, land.b) * wild * (1. - smoothstep(.3, 1.2, fp));
		snow = mix(snow, vec3(.60, .73, .90), shown * (.35 * smoothstep(1., .55, away) + .65 * stripe(away - .38, .09, fp)));
		snow = mix(snow, vec3(.85, .92, 1.), shown * .5 * stripe(away - .62, .07, fp));
	}

	// Rock breaks through where facets are too steep to hold snow.
	if (rocky > 0.) {
		float wear = texture(grain, world.xz * .017 + world.y * .009).r - .5;
		float ledge = texture(grain, vec2(world.y * .034 + wear * .07, dot(world.xz, vec2(.0021, .0013)))).r;
		float line = .38 + wear * .34 + .20 * smoothstep(14., 50., world.y) - .17 * smoothstep(60., 115., world.y);
		float bare = smoothstep(.012, -.012, n.y - line) * smoothstep(.55, .95, rocky);
		vec3 rock = mix(vec3(.030, .045, .085), vec3(.085, .095, .135), smoothstep(.38, .62, ledge));
		rock = mix(rock, vec3(.155, .125, .130), smoothstep(.60, .72, ledge) * .8);
		// Snow lies along the widest ledges of the cliffs.
		bare *= 1. - .9 * smoothstep(.54, .60, texture(grain, vec2(world.y * .021 - wear * .3, dot(world.xz, vec2(.004, -.003)))).r) * smoothstep(.30, .52, n.y);
		snow = mix(snow, rock, bare);
		bend *= 1. - rocky;
		wild *= 1. - bare;
	}
	n = normalize(n + vec3(-bend.x, 0., -bend.y) * (1. - rocky));

	// Wind-polished pond ice with trapped frost.
	float shore = pond.z - distance(world.xz, pond.xy);
	float clear = 0.;
	if (shore > -1.) {
		float frost = texture(grain, world.xz * .16).r;
		clear = smoothstep(-.12, .12, shore - .9 + (frost - .5) * 5. * smoothstep(5., 0., shore));
		float crack = 1. - smoothstep(.0, .022, abs(texture(grain, world.xz * .041).r - .5));
		vec3 ice = mix(vec3(.10, .27, .42), vec3(.45, .66, .80), smoothstep(.42, .72, frost)) + crack * .22;
		snow = mix(snow, ice, clear);
		n = normalize(mix(n, vec3(0., 1., 0.), clear));
		EMISSION += haze * clear * .55 * pow(1. - max(dot(n, to_eye), 0.), 4.);
		wild *= 1. - clear;
	}

	ALBEDO = snow;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	sunlit = 1. - land.r * baked_shadow * smoothstep(shadow_range.x, shadow_range.y, far);
	glint = 0.;
	if (sparkle > 0. && far < 22. && rocky < .5) {
		vec3 half_way = normalize(sun_direction + to_eye);
		vec2 fp = fwidth(world.xz);
		float foot = max(fp.x, fp.y);
		glint = .8 * crystals(world.zx * 23. + 5.3, half_way, foot * 23.);
		if (fine) {
			glint += crystals(world.xz * 61., half_way, foot * 61.);
		}
		glint *= sparkle * (1. - smoothstep(14., 22., far)) * (1. - clear);
	}

	// Light that entered the snow leaves it again toward a low sun.
	float graze = pow(1. - max(dot(n, to_eye), 0.), 5.) * (1. - rocky);
	float through = pow(max(dot(-to_eye, sun_direction), 0.), 6.);
	EMISSION += ALBEDO * glow * graze * (.05 + .35 * through) * sunlit;
	// Stadium floodlights are cooler than the lamps along the trail.
	vec3 bulb = mix(lamp_color, vec3(.70, .83, 1.), COLOR.r);
	EMISSION += ALBEDO * bulb * land.g * lamps * (.2 + .8 * n.y);

	// The same exponential haze the environment applies to everything else,
	// plus mist pooled at the feet of the mountains.
	float veil = far * haze_density + mist * smoothstep(75., 170., far) * smoothstep(62., 0., world.y);
	FOG = vec4(haze, 1. - exp(-veil));
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	// Snow scatters light a little past the terminator.
	float wrapped = max(0., (facing + .12) / 1.12);
	float cast = LIGHT_IS_DIRECTIONAL ? sunlit : 1.;
	DIFFUSE_LIGHT += (wrapped + glint * 5. * step(0., facing)) * ATTENUATION * cast * LIGHT_COLOR / PI;
}
