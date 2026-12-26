shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Both eyes look out of one dark dome in front of the head, so its edge has a
// real distance and fuses in stereo. angle is measured from straight ahead.
uniform float aperture = 1.0;
uniform float strength = 0.0;
varying float angle;

void vertex() {
	angle = acos(clamp(-normalize(VERTEX).z, -1.0, 1.0));
}

void fragment() {
	ALBEDO = vec3(0.012, 0.025, 0.045);
	ALPHA = strength * smoothstep(aperture, aperture + 0.34, angle);
}
