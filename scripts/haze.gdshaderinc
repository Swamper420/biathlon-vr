// Aerial perspective, the same for every surface in the game. Set by atmosphere.gd.
// Linear light, not sRGB: without a hint, so that the sky, the fog and the surfaces agree.
global uniform vec4 haze_color;
global uniform vec4 haze_sunward;
global uniform float haze_density;
global uniform vec3 sun_toward;

// to_eye points from the surface to the camera in world space.
vec4 aerial(vec3 to_eye, float far) {
	float sunward = max(dot(-to_eye, sun_toward), 0.);
	return vec4(mix(haze_color.rgb, haze_sunward.rgb, sunward * sunward * sunward * sunward), 1. - exp(-far * haze_density));
}
