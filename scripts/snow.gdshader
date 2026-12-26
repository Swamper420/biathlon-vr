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
varying vec3 glint_tint;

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

// Each cell holds one ice crystal with its own tilt. It lights up when it mirrors
// the sun to the midpoint between the eyes, so both eyes see the same glint.
vec2 crystals(vec2 p, vec3 half_way, float fw) {
	vec2 id = floor(p);
	float a = hash(id);
	float b = hash(id + 71.7);
	vec3 tilt = normalize(vec3(a - .5, .64, b - .5));
	float dot_shape = 1. - smoothstep(.05, .23, length(fract(p) - .5 - vec2(b - .5, a - .5) * .48));
	float flash = dot_shape * smoothstep(.982, .997, dot(tilt, half_way)) * (1. - smoothstep(.35, .95, fw));
	return vec2(flash, a);
}

void vertex() {
	world = VERTEX;
	surface = NORMAL;
}

void fragment() {
	float far = length(VERTEX);
	vec3 n = normalize(surface);
	float rocky = COLOR.b;
	// Only compute screen-space facet normals on rocky mountain slopes (saves ALU on 80%+ of pixels).
	if (rocky > 0.001) {
		vec3 facet = normalize(cross(dFdx(world), dFdy(world)));
		facet *= sign(dot(facet, CAMERA_POSITION_WORLD - world));
		n = normalize(mix(n, facet, rocky));
	}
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
	if (fine && far < 60.) {
		ripple = texture(relief, (world.xz + broad * 5.) * vec2(.36, .13)).xy - .5;
	}
	float near_detail = 1. - smoothstep(12., 60., far);
	float wild = (1. - groomed) * (1. - COLOR.r * .55);
	vec2 bend = broad * (.45 + .9 * wild) + ripple * vec2(1., .6) * wild * near_detail * .8;
	float patches = texture(grain, world.xz * .012).r;

	vec3 snow = mix(vec3(.62, .74, .90), vec3(.80, .87, .96), smoothstep(.24, .70, patches));

	if (groomed > 0. && far < 130.) {
		vec2 outward = -normalize(aside);
		// Crisp groomed corduroy: 8 cm ribs that catch raking light from the side.
		float ribs = across * 12.;
		float rib_fade = (1. - smoothstep(.18, .58, fw * 12.)) * groomed;
		float rib = cos(ribs * TAU);
		bend += outward * sin(ribs * TAU) * .36 * rib_fade;
		snow *= 1. + rib * .055 * rib_fade;
		// Joints between the passes of the groomer.
		snow *= 1. - .11 * stripe(abs(across) - 1.18, .025, fw) * groomed;
		// Classic dual ski tracks pressed into the corduroy with 3D normal relief.
		float set_track = abs(across) - 1.86;
		float track_edge = abs(set_track) - .125;
		float groove = stripe(track_edge, .038, fw);
		float lip = stripe(abs(set_track) - .175, .022, fw);
		float track_slope = sign(across) * sign(set_track) * sign(track_edge);
		bend += outward * track_slope * (groove * .42 - lip * .28) * (1. - smoothstep(18., 55., far));
		snow = mix(snow, vec3(.44, .63, .88), groove * .82);
		snow = mix(snow, vec3(.93, .97, 1.), lip * .52);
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
		bend.x += sin(world.x * 9. * TAU) * .24 * rolled * (1. - smoothstep(.2, .6, fx * 9.));
		snow *= 1. + rib * .038 * rolled;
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
		snow = mix(snow, vec3(.58, .72, .91), shown * (.35 * smoothstep(1., .55, away) + .65 * stripe(away - .38, .09, fp)));
		snow = mix(snow, vec3(.88, .94, 1.), shown * .52 * stripe(away - .62, .07, fp));
	}

	// Rock breaks through where facets are too steep to hold snow.
	if (rocky > 0.001) {
		float wear = texture(grain, world.xz * .017 + world.y * .009).r - .5;
		float ledge = texture(grain, vec2(world.y * .034 + wear * .07, dot(world.xz, vec2(.0021, .0013)))).r;
		float line = .38 + wear * .34 + .20 * smoothstep(14., 50., world.y) - .17 * smoothstep(60., 115., world.y);
		float bare = smoothstep(.012, -.012, n.y - line) * smoothstep(.55, .95, rocky);
		vec3 rock = mix(vec3(.032, .048, .090), vec3(.092, .105, .148), smoothstep(.38, .62, ledge));
		rock = mix(rock, vec3(.165, .135, .142), smoothstep(.60, .72, ledge) * .82);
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
		vec3 ice = mix(vec3(.09, .27, .44), vec3(.48, .69, .84), smoothstep(.42, .72, frost)) + crack * .24;
		snow = mix(snow, ice, clear);
		n = normalize(mix(n, vec3(0., 1., 0.), clear));
		EMISSION += haze * clear * .60 * pow(1. - max(dot(n, to_eye), 0.), 3.8);
		wild *= 1. - clear;
	}

	ALBEDO = snow;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	sunlit = 1. - land.r * baked_shadow * smoothstep(shadow_range.x, shadow_range.y, far);
	glint = 0.;
	glint_tint = vec3(1.0);
	if (sparkle > 0. && far < 24. && rocky < .5) {
		vec3 half_way = normalize(sun_direction + to_eye);
		vec2 fp = fwidth(world.xz);
		float foot = max(fp.x, fp.y);
		vec2 c1 = crystals(world.zx * 24. + 5.3, half_way, foot * 24.);
		glint = .95 * c1.x;
		float hue = c1.y;
		if (fine) {
			vec2 c2 = crystals(world.xz * 64., half_way, foot * 64.);
			glint += 1.15 * c2.x;
			hue = mix(hue, c2.y, step(c1.x, c2.x));
		}
		// Subtle prismatic diamond-dust tint: cool ice-blue to warm sunlit gold.
		glint_tint = mix(vec3(0.78, 0.92, 1.15), vec3(1.12, 1.02, 0.86), hue);
		glint *= sparkle * (1. - smoothstep(14., 24., far)) * (1. - clear);
	}

	// Subsurface forward-scattering sheen when snow faces a low sun.
	float graze = pow(1. - max(dot(n, to_eye), 0.), 4.5) * (1. - rocky);
	float through = pow(max(dot(-to_eye, sun_direction), 0.), 5.);
	EMISSION += ALBEDO * glow * graze * (.06 + .38 * through) * sunlit;
	// Stadium floodlights are cooler than the lamps along the trail.
	vec3 bulb = mix(lamp_color, vec3(.70, .83, 1.), COLOR.r);
	EMISSION += ALBEDO * bulb * land.g * lamps * (.2 + .8 * n.y);

	// Exponential alpine haze plus mist pooled at the feet of the mountains.
	float veil = far * haze_density + mist * smoothstep(75., 170., far) * smoothstep(62., 0., world.y);
	FOG = vec4(haze, 1. - exp(-veil));
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	// Soft blue subsurface snow bounce across the shadow terminator.
	float wrapped = max(0., (facing + .16) / 1.16);
	float cast = LIGHT_IS_DIRECTIONAL ? sunlit : 1.;
	float lit = wrapped * ATTENUATION * cast;
	vec3 shade_bounce = vec3(0.68, 0.83, 1.0) * (1.0 - smoothstep(0.0, 0.45, lit)) * 0.08 * LIGHT_COLOR / PI;
	vec3 direct = (vec3(lit) + glint_tint * glint * 6.0 * step(0., facing) * ATTENUATION * cast) * LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += direct + shade_bounce;
}
