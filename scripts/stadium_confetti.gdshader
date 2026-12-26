shader_type spatial;
render_mode unshaded, cull_disabled;
// Paper falls from the finish arch once per celebration. No particle system:
// the position is a function of the time since the horn.
uniform float age = 0.;
uniform vec3 wind = vec3(0.);
uniform vec3 daylight = vec3(1.);

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	float t = max(0., age - r.w * 4.5);
	float fall = 1.15 + .6 * r.x;
	float height = MODEL_MATRIX[3].y;
	float landed = min(t * fall, height - .06);
	float spin = landed * (3. + 5. * r.y) + r.z * 6.;
	vec3 p = VERTEX;
	p = vec3(p.x, p.y * cos(spin), p.y * sin(spin));
	float yaw = r.y * 6.3 + landed;
	p = vec3(p.x * cos(yaw) + p.z * sin(yaw), p.y, p.z * cos(yaw) - p.x * sin(yaw));
	float shown = step(.001, t) * (1. - smoothstep(13., 16., age));
	VERTEX = p * shown + vec3(sin(landed * 1.4 + r.z * 6.) * .5 + wind.x * landed * .09, -landed, cos(landed * 1.1 + r.x * 6.) * .5);
	COLOR.rgb *= .75 + .25 * abs(cos(spin));
}

void fragment() {
	ALBEDO = COLOR.rgb * daylight;
}
