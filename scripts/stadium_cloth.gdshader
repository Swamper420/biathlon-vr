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
	float ripple = sin(s * 6.5 - flutter * 1.7 + phase + v);
	float slope = cos(s * 6.5 - flutter * 1.7 + phase + v);
	float shade = 0.;
	if (mode < .5) {
		// Same scale as the range briefing: horizontal in a 4 m/s crosswind.
		float angle = asin(clamp(speed * .25, 0., 1.)) * .92 + ripple * (.03 + speed * .012) * (.4 + s);
		vec3 fly = along * sin(angle) - vec3(0., cos(angle), 0.);
		vec3 rise = along * cos(angle) + vec3(0., sin(angle), 0.);
		float bend = (.025 + .012 * speed) * (.25 + s);
		VERTEX = at + fly * s * width + rise * (.5 - v) * drop * (1. - .5 * s)
			+ vec3(-along.z, 0., along.x) * ripple * bend * 1.6;
		shade = slope * .11;
	} else if (mode < 1.5) {
		float lift = clamp(.75 + speed * .22 + cheer * .1, 0., 1.5);
		vec3 fly = along * sin(lift) - vec3(0., cos(lift), 0.);
		VERTEX = at + fly * s * width - vec3(0., v * drop, 0.)
			+ vec3(-along.z, 0., along.x) * ripple * s * (.08 + .05 * speed) * width * .5;
		VERTEX.y += ripple * s * .04;
		shade = slope * (.08 + .09 * s);
	} else {
		float sway = sin(flutter * .7 + phase + v * 3. + s * 1.5);
		VERTEX += normalize(MODEL_MATRIX[2].xyz) * sway * v * (.05 + .03 * speed);
		shade = cos(flutter * .7 + phase + v * 3. + s * 1.5) * .09 * v;
	}
	COLOR.rgb *= .92 + shade;
	other = INSTANCE_CUSTOM.rgb * (.92 + shade);
	design = floor(mod(code, 10.));
}

void fragment() {
	float mark = 0.;
	if (design < .5) {
		mark = step(.68, UV.x);
	} else if (design < 1.5) {
		mark = step(abs(UV.y - .5), .17);
	} else if (design < 2.5) {
		mark = step(UV.x * .55 + abs(UV.y - .5), .42);
	} else if (design < 3.5) {
		mark = step(.5, fract((UV.x - UV.y * .4) * 2.5));
	} else {
		mark = max(step(UV.y, .1), step(abs(UV.y - .62 + abs(UV.x - .5) * .5), .1));
	}
	ALBEDO = mix(COLOR.rgb, other, mark) * daylight;
}
