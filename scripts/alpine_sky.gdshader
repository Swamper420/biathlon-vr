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

// Two-octave cloud density (cuts sky texture bandwidth in half on Mobile VR).
float density(vec2 uv) {
	return texture(clouds, uv).r * .68 + texture(clouds, uv * 2.8 + .37).r * .32;
}

vec3 starlight(vec3 dir) {
	vec3 p = dir * 64.;
	vec3 cell = floor(p);
	float pick = hash(cell);
	vec3 at = cell + .3 + .4 * vec3(hash(cell + 3.1), hash(cell + 7.7), hash(cell + 13.3));
	float shape = 1. - smoothstep(.025, .14, length(p - at));
	float power = smoothstep(.89, 1., pick);
	return mix(vec3(.62, .80, 1.), vec3(1., .88, .72), hash(cell + 21.)) * shape * power * power * 2.9;
}

// Layered aurora curtains hang over the alpine peaks with shimmering vertical rays.
vec3 curtains(vec3 dir) {
	vec3 sum = vec3(0.);
	if (dir.y < .05) {
		return sum;
	}
	float gain = 1. / float(aurora_steps);
	for (int i = 0; i < aurora_steps; i++) {
		float t = (float(i) + .5) * gain;
		vec2 at = dir.xz / (dir.y + .11) * (1. + t * .45);
		float bend = texture(clouds, at * vec2(.05, .028) + vec2(TIME * .0014, .2)).r - .5;
		float fold = at.y + 2.0 + bend * 4.4 + .38 * sin(at.x * .95 + TIME * .06);
		float ray = texture(clouds, vec2(at.x * .21 + bend * .65 - TIME * .002, .71)).r;
		float sheet = exp(-fold * fold * 8.5) + .55 * exp(-(fold - 1.05) * (fold - 1.05) * 13.);
		// Emerald base -> electric cyan mid -> violet upper fringe.
		vec3 hue = mix(vec3(.05, .98, .56), vec3(.12, .72, .95), smoothstep(.12, .52, t));
		hue = mix(hue, vec3(.48, .16, .92), smoothstep(.48, 1., t));
		sum += hue * sheet * smoothstep(.30, .66, ray) * (1. - t * .68);
	}
	return sum * gain * 1.25 * smoothstep(.05, .20, dir.y);
}

void sky() {
	float h = max(EYEDIR.y, 0.);
	vec3 color = mix(haze, middle, smoothstep(0., haze_height, h));
	color = mix(color, zenith, smoothstep(haze_height * .65, .92, h));
	float sun = 0.;
	vec2 toward = vec2(0.);
	if (LIGHT0_ENABLED) {
		sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.);
		toward = LIGHT0_DIRECTION.xz;
		// Subtle warm/cool Mie horizon scatter hugging the alpine ridge toward the sun.
		float horizon_band = exp(-h * 6.5) * pow(sun, 3.0);
		color += glow * glow_strength * horizon_band * 0.35;
	}
	if (stars > 0.) {
		color += starlight(EYEDIR) * stars * smoothstep(.07, .34, h);
	}
	if (aurora > 0. && !AT_CUBEMAP_PASS) {
		color += curtains(EYEDIR) * aurora;
	}
	color += glow * glow_strength * (.34 * pow(sun, 5.) + .62 * pow(sun, 42.) + 1.45 * pow(sun, 380.));
	vec3 face = glow * disk * smoothstep(.99952, .99976, sun);
	if (stars > 0. && sun > .9985) {
		// The moon: larger than life, with maria.
		vec2 spot = (EYEDIR.xz - LIGHT0_DIRECTION.xz) * 9.;
		face = glow * disk * smoothstep(.99895, .99915, sun) * (.64 + .48 * smoothstep(.35, .62, texture(clouds, spot + .3).r));
	}
	color += face;

	vec2 uv = EYEDIR.xz / (h + .17) * .085;
	float thick = density(uv);
	float veil = smoothstep(cover, cover + softness, thick) * smoothstep(.015, .16, h);
	// Single-tap shadow offset halves cloud texture bandwidth on Mobile GPU.
	float ahead = texture(clouds, uv + toward * .014).r;
	float shadowed = clamp(.56 + (thick - ahead) * 5.5, 0., 1.);
	vec3 cloud = mix(cloud_shade, cloud_lit, shadowed);
	// Crisp silver-lining rim when clouds pass near the sun.
	float silver = pow(sun, 18.) * (1. - veil * .65);
	cloud += glow * glow_strength * (.52 * pow(sun, 7.) + 1.55 * silver);
	color = mix(color, cloud, veil * .92);
	COLOR = mix(haze, color, smoothstep(-.02, .05, EYEDIR.y));
}
