shader_type spatial;
// Conifers and birches. COLOR.a is how readily a facet collects snow.
// INSTANCE_CUSTOM: snow load, hue, height in metres, light from the nearest lamp.
render_mode specular_disabled, cull_disabled;

uniform vec3 haze : source_color = vec3(.6, .75, .95);
uniform float haze_density = .0025;
uniform vec3 sun_direction = vec3(0., 1., 0.);
uniform vec3 lamp_color : source_color = vec3(1., .82, .60);
uniform float lamps = 0.;
uniform float wind = .3;

varying vec3 tint;
varying float lamp_light;
varying float inside;
varying float snow_amt;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = root.x * .31 + root.z * .23;
	// Squared height keeps the trunk planted while boughs sway organically in the wind.
	float gust = sin(TIME * 1.15 + phase) * .60 + sin(TIME * 2.4 + phase * 2.7) * .25 + .40;
	float flutter = sin(TIME * 3.8 + phase * 4.1 + VERTEX.x * 7.0) * .06;
	vec3 lean = vec3(1., 0., .35) * (gust + flutter) * wind * .014 * INSTANCE_CUSTOM.z * VERTEX.y * VERTEX.y;
	float scale_sq = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.001);
	VERTEX.xz += (vec4(lean, 0.) * MODEL_MATRIX).xz / scale_sq;
	VERTEX.y += flutter * wind * .006 * length(VERTEX.xz);
	float snow = smoothstep(.42, .60, COLOR.a + INSTANCE_CUSTOM.x - .48) * step(.01, COLOR.a);
	snow_amt = snow;
	vec3 needles = COLOR.rgb * mix(vec3(.74, .88, 1.10), vec3(1.32, 1.14, .74), INSTANCE_CUSTOM.y);
	// Crisp sunlit snow caps on upper boughs, deep alpine needles beneath.
	tint = mix(needles, vec3(.84, .91, .98), snow);
	inside = .52 + .48 * smoothstep(.0, .78, VERTEX.y);
	lamp_light = INSTANCE_CUSTOM.w * (1. - smoothstep(.15, .85, VERTEX.y));
}

void fragment() {
	ALBEDO = tint;
	AO = inside;
	AO_LIGHT_AFFECT = .38;
	EMISSION = tint * lamp_color * lamp_light * lamps;
	FOG = vec4(haze, 1. - exp(-length(VERTEX) * haze_density));
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float wrapped = max(0., (facing + .28) / 1.28);
	// Warm sunlit needle translucency when backlit, soft blue snow bounce in shadow.
	float backlit = pow(max(0., dot(-VIEW, LIGHT)), 3.0) * (1. - snow_amt) * 0.22;
	vec3 scatter = mix(vec3(0.45, 0.80, 0.32) * backlit, vec3(0.68, 0.82, 1.0) * (1. - wrapped) * 0.07, snow_amt);
	DIFFUSE_LIGHT += (vec3(wrapped) + scatter) * ATTENUATION * LIGHT_COLOR / PI;
}
