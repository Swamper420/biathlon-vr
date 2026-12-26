shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;
// One draw for every flag. The mesh is a unit sheet: UV.x runs along the fly,
// UV.y down the hoist. Each instance's basis stores its length and height.
// INSTANCE_CUSTOM.a = 10 * mode + pattern + phase, with these modes:
//   0 wind ribbon: turns around its pole, angle shows the speed
//   1 flagpole:    hoist stays on the pole, the fly sags in light wind
//   2 banner:      hangs from its upper edge
uniform vec3 wind = vec3(1., 0., 0.);
uniform float flutter = 0.;
uniform vec3 daylight = vec3(1.);
uniform float cheer = 0.;
varying vec3 other;
varying flat float design;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float width = length(MODEL_MATRIX[0].xyz);
	float drop = length(MODEL_MATRIX[1].xyz);
	float code = INSTANCE_CUSTOM.a;
	float mode = floor(code * .1);
	float phase = fract(code) * 31.;
	float s = UV.x;
	float v = UV.y;
	float speed = length(wind.xz);
	vec3 along = speed > .01 ? vec3(wind.x, 0., wind.z) / speed : vec3(1., 0., 0.);
	// Dual-frequency traveling wave: broad billow + crisp trailing-edge flutter.
	float w1 = s * 6.2 - flutter * 1.65 + phase + v * 0.85;
	float w2 = s * 13.5 - flutter * 3.1 + phase * 1.7 - v * 1.4;
	float ripple = sin(w1) * 0.78 + sin(w2) * 0.22 * s;
	float slope = cos(w1) * 0.78 + cos(w2) * 0.35 * s;
	float shade = 0.;
	if (mode < .5) {
		// Same scale as the range briefing: horizontal in a 4 m/s crosswind.
		float angle = asin(clamp(speed * .25, 0., 1.)) * .92 + ripple * (.03 + speed * .012) * (.4 + s);
		vec3 fly = along * sin(angle) - vec3(0., cos(angle), 0.);
		vec3 rise = along * cos(angle) + vec3(0., sin(angle), 0.);
		float bend = (.025 + .012 * speed) * (.25 + s);
		VERTEX = at + fly * s * width + rise * (.5 - v) * drop * (1. - .5 * s)
			+ vec3(-along.z, 0., along.x) * ripple * bend * 1.65;
		shade = slope * .13;
	} else if (mode < 1.5) {
		float lift = clamp(.75 + speed * .22 + cheer * .1, 0., 1.5);
		vec3 fly = along * sin(lift) - vec3(0., cos(lift), 0.);
		VERTEX = at + fly * s * width - vec3(0., v * drop, 0.)
			+ vec3(-along.z, 0., along.x) * ripple * s * (.085 + .05 * speed) * width * .52;
		VERTEX.y += ripple * s * .045;
		shade = slope * (.09 + .11 * s);
	} else {
		float sway = sin(flutter * .75 + phase + v * 3.2 + s * 1.5) * 0.8 + sin(flutter * 1.8 + phase * 2.1 + v * 6.0) * 0.2;
		VERTEX += normalize(MODEL_MATRIX[2].xyz) * sway * v * (.055 + .032 * speed);
		shade = cos(flutter * .75 + phase + v * 3.2 + s * 1.5) * .11 * v;
	}
	float fold = .93 + shade;
	COLOR.rgb *= fold;
	other = INSTANCE_CUSTOM.rgb * fold;
	design = floor(mod(code, 10.));
}

void fragment() {
	float fw = max(max(fwidth(UV.x), fwidth(UV.y)), 0.004);
	float mark = 0.;
	if (design < .5) {
		mark = smoothstep(.68 - fw, .68 + fw, UV.x);
	} else if (design < 1.5) {
		mark = 1. - smoothstep(.17 - fw, .17 + fw, abs(UV.y - .5));
	} else if (design < 2.5) {
		mark = 1. - smoothstep(.42 - fw, .42 + fw, UV.x * .55 + abs(UV.y - .5));
	} else if (design < 3.5) {
		float diag = fract((UV.x - UV.y * .4) * 2.5);
		mark = smoothstep(.5 - fw * 2.5, .5 + fw * 2.5, diag);
	} else {
		float top_bar = 1. - smoothstep(.10 - fw, .10 + fw, UV.y);
		float chevron = 1. - smoothstep(.10 - fw, .10 + fw, abs(UV.y - .62 + abs(UV.x - .5) * .5));
		mark = max(top_bar, chevron);
	}
	// Slight sunlit fabric vibrancy boost along raised folds.
	ALBEDO = mix(COLOR.rgb, other, mark) * daylight * 1.04;
}
