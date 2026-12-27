shader_type spatial;
render_mode specular_disabled;
#include "res://scripts/haze.gdshaderinc"
#include "res://scripts/lamplight.gdshaderinc"
// Spectators. UV.x is the body part, UV.y the arm it hangs from (-1, 0, 1).
// COLOR is coat color and a random phase, INSTANCE_CUSTOM is the accent color
// (in linear space) and what the right hand holds: 0 nothing, 1 flag, 2 cowbell.
uniform float excitement = 0.;
uniform float wave = 0.;
uniform float sag = 0.;
uniform vec4 runner = vec4(0.);
varying vec3 paint;
varying float shade;
varying vec3 lamp;

const vec3 SKIN[3] = { vec3(.50, .27, .18), vec3(.17, .08, .045), vec3(.58, .34, .25) };

void vertex() {
	float id = COLOR.a;
	float part = floor(UV.x + .5);
	float side = UV.y;
	float held = floor(INSTANCE_CUSTOM.a + .5);
	vec3 at = MODEL_MATRIX[3].xyz;

	// The runner lifts only nearby fans, the wave crest travels along the seats.
	float mood = excitement + runner.w * (1. - smoothstep(4., 17., distance(at.xz, runner.xz)));
	mood += wave * .5 * pow(.5 + .5 * sin((at.x + at.z) * .22 - TIME * 3.4), 6.);
	mood *= .62 + .76 * fract(id * 7.31);
	float beat = TIME * (5.4 + 1.9 * fract(id * 3.7)) + id * 41.;
	float up = smoothstep(.62, .74, mood);

	if (part > 4.5) {
		if (held == 1. ? part > 6.5 : (held != 2. || part < 6.5)) {
			VERTEX = vec3(0., .5, 0.);
		}
	}
	if (side != 0.) {
		float clap = smoothstep(.12, .4, mood) * (1. - up);
		float out_angle = mix(.05 + .1 * fract(id * 5.), .1 + .22 * sin(beat * 1.6), clap);
		float fore = mix(.25 + .6 * fract(id * 9.), 1.35, clap);
		// Arms go up past the chest, not out to the sides.
		out_angle = mix(out_angle, 2.72 + .22 * sin(beat + side), up * up);
		fore = mix(fore, .25, up) + 1.5 * up * (1. - up);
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
	VERTEX.y += abs(sin(beat * .5)) * .13 * up;

	lamp = lamplight(at, normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz));
	// Legs and the seat rows shade each other.
	shade = mix(.35, 1., smoothstep(.1, 1.35, VERTEX.y));
	vec3 accent = INSTANCE_CUSTOM.rgb;
	if (part < .5) {
		paint = COLOR.rgb;
	} else if (part < 1.5) {
		paint = mix(vec3(.022, .024, .030), vec3(.075, .070, .065), step(.6, fract(id * 13.)));
	} else if (part < 2.5) {
		paint = SKIN[int(fract(id * 17.) * 2.99)];
	} else if (part < 3.5) {
		float style = fract(id * 23.);
		paint = style < .25 ? accent * .8 : (style < .5 ? COLOR.rgb * .7 : (style < .75 ? vec3(.030, .032, .038) : vec3(.22, .21, .20)));
	} else if (part < 5.) {
		paint = mix(accent * .7, vec3(.05), step(.4, fract(id * 31.)));
	} else if (part < 5.5) {
		paint = vec3(.32, .22, .14);
	} else if (part < 6.5) {
		paint = mix(accent, vec3(.62), step(.2, fract(UV.x)));
	} else {
		paint = vec3(.36, .25, .11);
	}
}

void fragment() {
	ALBEDO = paint;
	ROUGHNESS = 1.;
	AO = shade;
	EMISSION = paint * lamp * shade;
	FOG = aerial(normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.)).xyz), length(VERTEX));
}
