shader_type spatial;
render_mode unshaded;
// Seven-segment timing clock. Every digit comes from one uniform, so a running
// clock costs no text layout and no viewport.
uniform float seconds = 0.;

const int SEGMENTS[10] = { 63, 6, 91, 79, 102, 109, 125, 7, 127, 111 };

float bar(vec2 p, vec2 a, vec2 b, float blur) {
	vec2 along = b - a;
	float t = clamp(dot(p - a, along) / dot(along, along), 0., 1.);
	return smoothstep(.085 + blur, .085 - blur, distance(p, a + along * t));
}

float digit(vec2 p, int value, float blur) {
	int bits = SEGMENTS[value];
	vec2 l = vec2(.1, 0.);
	vec2 h = vec2(0., .1);
	float lit = 0.;
	vec2 tl = vec2(.18, .85); vec2 tr = vec2(.72, .85);
	vec2 ml = vec2(.18, .5); vec2 mr = vec2(.72, .5);
	vec2 bl = vec2(.18, .15); vec2 br = vec2(.72, .15);
	if ((bits & 1) != 0) lit = max(lit, bar(p, tl + l, tr - l, blur));
	if ((bits & 2) != 0) lit = max(lit, bar(p, tr - h, mr + h * .6, blur));
	if ((bits & 4) != 0) lit = max(lit, bar(p, mr - h * .6, br + h, blur));
	if ((bits & 8) != 0) lit = max(lit, bar(p, bl + l, br - l, blur));
	if ((bits & 16) != 0) lit = max(lit, bar(p, ml - h * .6, bl + h, blur));
	if ((bits & 32) != 0) lit = max(lit, bar(p, tl - h, ml + h * .6, blur));
	if ((bits & 64) != 0) lit = max(lit, bar(p, ml + l, mr - l, blur));
	return lit;
}

void fragment() {
	// Cells: M M : S S . T, where separators are a third of a digit wide.
	vec2 p = vec2(UV.x * 5.9 - .1, (1. - UV.y) * 1.3 - .15);
	float blur = clamp(fwidth(p.y), .01, .12);
	int tenths = int(seconds * 10. + .01);
	int minutes = min(tenths / 600, 99);
	int rest = (tenths / 10) % 60;
	float lit = 0.;
	if (p.x < 1.) {
		lit = minutes > 9 ? digit(p, minutes / 10, blur) : 0.;
	} else if (p.x < 2.) {
		lit = digit(p - vec2(1., 0.), minutes % 10, blur);
	} else if (p.x < 2.4) {
		lit = max(bar(p, vec2(2.13, .66), vec2(2.131, .66), blur), bar(p, vec2(2.13, .34), vec2(2.131, .34), blur));
	} else if (p.x < 3.4) {
		lit = digit(p - vec2(2.4, 0.), rest / 10, blur);
	} else if (p.x < 4.4) {
		lit = digit(p - vec2(3.4, 0.), rest % 10, blur);
	} else if (p.x < 4.75) {
		lit = bar(p, vec2(4.52, .13), vec2(4.521, .13), blur);
	} else {
		lit = digit(p - vec2(4.75, 0.), tenths % 10, blur);
	}
	ALBEDO = mix(vec3(.006, .016, .035), vec3(1., .52, .06), lit);
}
