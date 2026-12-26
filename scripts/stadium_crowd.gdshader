shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Spectators. UV.x is the body part, UV.y the arm it hangs from (-1, 0, 1).
// COLOR is coat color and a random phase, INSTANCE_CUSTOM is the accent color
// (in linear space) and what the right hand holds: 0 nothing, 1 flag, 2 cowbell, 3 waved cloth.
uniform float excitement = 0.;
uniform float wave = 0.;
uniform float sag = 0.;
uniform vec4 runner = vec4(0.);
uniform vec3 fill = vec3(0.);
varying vec3 paint;

const vec3 SKIN[3] = { vec3(.86, .43, .26), vec3(.42, .18, .09), vec3(.95, .55, .37) };

void vertex() {
	float id = COLOR.a;
	float part = floor(UV.x + .5);
	float side = UV.y;
	float held = floor(INSTANCE_CUSTOM.a + .5);
	vec3 at = MODEL_MATRIX[3].xyz;

	// The runner lifts only nearby fans, the wave crest travels along the seats.
	float mood = excitement + runner.w * (1. - smoothstep(4., 17., distance(at.xz, runner.xz)));
	mood += wave * pow(.5 + .5 * sin((at.x + at.z) * .22 - TIME * 3.4), 6.);
	mood *= .62 + .76 * fract(id * 7.31);
	float beat = TIME * (5.4 + 1.9 * fract(id * 3.7)) + id * 41.;
	float up = smoothstep(.34, .95, mood);

	if (part > 4.5) {
		bool shown = held == 1. ? part < 6.5 : (held == 2. ? part > 6.5 : held == 3. && abs(part - 6.) < .5);
		if (!shown) {
			VERTEX = vec3(0., .5, 0.);
		} else if (held == 3.) {
			VERTEX.y += .55;
		}
	}
	if (side != 0.) {
		float clap = smoothstep(.12, .4, mood) * (1. - up);
		float out_angle = mix(.05 + .1 * fract(id * 5.), .1 + .22 * sin(beat * 1.6), clap);
		float fore = mix(.25 + .6 * fract(id * 9.), 1.35, clap);
		out_angle = mix(out_angle, 2.45 + .32 * sin(beat + side), up);
		fore = mix(fore, .25, up);
		if (side > 0. && held > .5) {
			// Flags and bells never rest completely.
			float swing = sin(beat * (held == 2. ? 1.9 : .62));
			out_angle = mix(1.95, 2.5, up) + swing * mix(.13, .5, up);
			fore = .35;
		}
		vec3 p = VERTEX - vec3(side * .235, 1.34, 0.);
		if (part > 5.5 && part < 6.5) {
			p.z += sin(p.x * 9. - beat * 1.4) * (p.x + .02) * .28;
		}
		p = vec3(p.x, p.y * cos(fore) - p.z * sin(fore), p.y * sin(fore) + p.z * cos(fore));
		vec3 n = vec3(NORMAL.x, NORMAL.y * cos(fore) - NORMAL.z * sin(fore), NORMAL.y * sin(fore) + NORMAL.z * cos(fore));
		float c = cos(out_angle);
		float s = sin(out_angle) * side;
		VERTEX = vec3(p.x * c - p.y * s, p.x * s + p.y * c, p.z) + vec3(side * .235, 1.34, 0.);
		NORMAL = vec3(n.x * c - n.y * s, n.x * s + n.y * c, n.z);
	}
	// Idle weight shifts turn into hops. Disappointment droops from the waist.
	VERTEX.x += sin(TIME * (1.1 + id) + id * 30.) * .022 * VERTEX.y + sin(beat * .5) * .05 * up * VERTEX.y;
	float droop = sag * (.4 + .6 * fract(id * 11.)) * smoothstep(.7, 1.6, VERTEX.y);
	VERTEX.z -= droop * .17;
	VERTEX.y -= droop * .09;
	VERTEX.y += abs(sin(beat * .5)) * .24 * up;

	vec3 accent = INSTANCE_CUSTOM.rgb;
	if (part < .5) {
		paint = COLOR.rgb;
	} else if (part < 1.5) {
		paint = mix(vec3(.018, .035, .08), COLOR.rgb * .35, step(.7, fract(id * 13.)));
	} else if (part < 2.5) {
		paint = SKIN[int(fract(id * 17.) * 2.99)];
	} else if (part < 3.5) {
		// Glasses share the hat's part number with a fraction.
		float style = fract(id * 23.);
		paint = style < .55 ? accent : (style < .8 ? COLOR.rgb * .55 : vec3(.03, .06, .16));
		paint = mix(paint, vec3(.01, .012, .02), step(.2, fract(UV.x)));
	} else if (part < 5.) {
		paint = accent;
	} else if (part < 5.5) {
		paint = vec3(.32, .22, .14);
	} else if (part < 6.5) {
		paint = mix(accent, vec3(.85, .9, .95), step(.2, fract(UV.x)));
	} else {
		paint = vec3(.78, .48, .1);
	}
}

void fragment() {
	ALBEDO = paint;
	ROUGHNESS = 1.;
	EMISSION = paint * fill;
}
