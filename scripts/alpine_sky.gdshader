shader_type sky;
// Horizon color equals the fog color, so the farthest ridges dissolve into it.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 zenith : source_color = vec3(.05, .19, .48);
uniform vec3 middle : source_color = vec3(.22, .52, .86);
uniform vec3 haze : source_color = vec3(.6, .75, .95);
uniform vec3 glow : source_color = vec3(1., .9, .75);
uniform vec3 cloud_lit : source_color = vec3(1.);
uniform vec3 cloud_shade : source_color = vec3(.55, .66, .82);
uniform float glow_strength = .5;
uniform float disk = 6.;
// Noise level where clouds begin, and how soft their edges are.
uniform float cover = .55;
uniform float softness = .25;
uniform float haze_height = .22;
uniform float stars = 0.;
uniform float aurora = 0.;
uniform int aurora_steps = 9;

float hash(vec3 p) {
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float density(vec2 uv) {
	return texture(clouds, uv).r * .62 + texture(clouds, uv * 2.7 + .37).r * .27 + texture(clouds, uv * 7.1).r * .11;
}

vec3 starlight(vec3 dir) {
	vec3 p = dir * 62.;
	vec3 cell = floor(p);
	float pick = hash(cell);
	vec3 at = cell + .3 + .4 * vec3(hash(cell + 3.1), hash(cell + 7.7), hash(cell + 13.3));
	float shape = 1. - smoothstep(.03, .15, length(p - at));
	float power = smoothstep(.90, 1., pick);
	return mix(vec3(.62, .78, 1.), vec3(1., .88, .72), hash(cell + 21.)) * shape * power * power * 2.6;
}

// Curtains hang over the range. Light is summed up along thin vertical sheets.
vec3 curtains(vec3 dir) {
	vec3 sum = vec3(0.);
	if (dir.y < .06) {
		return sum;
	}
	float gain = 1. / float(aurora_steps);
	for (int i = 0; i < aurora_steps; i++) {
		float t = (float(i) + .5) * gain;
		vec2 at = dir.xz / (dir.y + .12) * (1. + t * .42);
		float bend = texture(clouds, at * vec2(.05, .028) + vec2(TIME * .0011, .2)).r - .5;
		float fold = at.y + 2.05 + bend * 4.2 + .35 * sin(at.x * .9 + TIME * .05);
		float ray = texture(clouds, vec2(at.x * .19 + bend * .6 - TIME * .0016, .71)).r;
		float sheet = exp(-fold * fold * 9.) + .5 * exp(-(fold - 1.1) * (fold - 1.1) * 14.);
		vec3 hue = mix(vec3(.06, .95, .52), vec3(.42, .16, .85), smoothstep(.25, 1., t));
		sum += hue * sheet * smoothstep(.34, .68, ray) * (1. - t * .72);
	}
	return sum * gain * smoothstep(.06, .22, dir.y);
}

void sky() {
	float h = max(EYEDIR.y, 0.);
	vec3 color = mix(haze, middle, smoothstep(0., haze_height, h));
	color = mix(color, zenith, smoothstep(haze_height * .7, .95, h));
	float sun = 0.;
	vec2 toward = vec2(0.);
	if (LIGHT0_ENABLED) {
		sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.);
		toward = LIGHT0_DIRECTION.xz;
	}
	if (stars > 0.) {
		color += starlight(EYEDIR) * stars * smoothstep(.08, .35, h);
	}
	if (aurora > 0. && !AT_CUBEMAP_PASS) {
		color += curtains(EYEDIR) * aurora;
	}
	color += glow * glow_strength * (.30 * pow(sun, 5.) + .55 * pow(sun, 42.) + 1.2 * pow(sun, 420.));
	vec3 face = glow * disk * smoothstep(.99955, .99975, sun);
	if (stars > 0. && sun > .9985) {
		// The moon: larger than life, with maria.
		vec2 spot = (EYEDIR.xz - LIGHT0_DIRECTION.xz) * 9.;
		face = glow * disk * smoothstep(.99895, .99915, sun) * (.62 + .5 * smoothstep(.35, .62, texture(clouds, spot + .3).r));
	}
	color += face;

	vec2 uv = EYEDIR.xz / (h + .17) * .085;
	float thick = density(uv);
	float veil = smoothstep(cover, cover + softness, thick) * smoothstep(.015, .16, h);
	// Compare with the density one step toward the sun to shade the underside.
	float shadowed = clamp(.55 + (thick - density(uv + toward * .012)) * 7., 0., 1.);
	vec3 cloud = mix(cloud_shade, cloud_lit, shadowed);
	cloud += glow * glow_strength * (.5 * pow(sun, 7.) + 1.4 * pow(sun, 60.) * (1. - veil * .7));
	color = mix(color, cloud, veil * .92);
	COLOR = mix(haze, color, smoothstep(-.02, .05, EYEDIR.y));
}
