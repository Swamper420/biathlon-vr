shader_type sky;
// A photographed sky, turned so that its sun stands where the DirectionalLight3D is.
// tools/bake_sky.py stores the upper hemisphere as sqrt(color / 4) with the sun in the middle column.
uniform sampler2D photo : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform float energy = 1.;
uniform float saturation = 1.;
uniform vec3 disc : source_color = vec3(1.);
uniform float disc_energy = 0.;
// Half the angle of the sun or moon.
uniform float disc_size = .0047;
// What the lower half of the world reflects back up: sunlit snow.
uniform vec3 ground : source_color = vec3(.5);
uniform float ground_energy = 1.;
// Falling snow hides the horizon in the same haze that hides the mountains.
uniform vec4 haze = vec4(0.);
uniform float murk = 0.;

void sky() {
	vec3 light = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0., 1., 0.);
	float azimuth = atan(EYEDIR.x, -EYEDIR.z) - atan(light.x, -light.z);
	vec2 uv = vec2(azimuth / TAU + .5, acos(clamp(EYEDIR.y, .004, 1.)) / PI * 2.);
	vec3 code = textureLod(photo, uv, AT_CUBEMAP_PASS ? 3. : 0.).rgb;
	vec3 color = code * code * 4.;
	color = mix(vec3(dot(color, vec3(.2126, .7152, .0722))), color, saturation) * energy;
	color = mix(color, haze.rgb, murk * exp(-max(EYEDIR.y, 0.) * .4));
	if (AT_CUBEMAP_PASS) {
		// Light from below, so shaded undersides get the bounce of the snow.
		color = mix(ground * ground_energy, color, smoothstep(-.06, .02, EYEDIR.y));
	} else {
		float angle = acos(clamp(dot(EYEDIR, light), -1., 1.));
		color += disc * disc_energy * (1. - smoothstep(disc_size * .92, disc_size * 1.08, angle));
	}
	COLOR = color;
}
