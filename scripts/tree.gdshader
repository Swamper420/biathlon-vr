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

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = root.x * .31 + root.z * .23;
	// Squared height keeps the trunk planted. The lean is in metres.
	float sway = sin(TIME * 1.1 + phase) * .6 + sin(TIME * 2.3 + phase * 2.7) * .25 + .45;
	vec3 lean = vec3(1., 0., .35) * sway * wind * .014 * INSTANCE_CUSTOM.z * VERTEX.y * VERTEX.y;
	VERTEX.xz += (vec4(lean, 0.) * MODEL_MATRIX).xz / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	float snow = smoothstep(.45, .62, COLOR.a + INSTANCE_CUSTOM.x - .5);
	vec3 needles = COLOR.rgb * mix(vec3(.72, .86, 1.12), vec3(1.35, 1.12, .72), INSTANCE_CUSTOM.y);
	tint = mix(needles, vec3(.80, .89, .97), snow * step(.01, COLOR.a));
	inside = .55 + .45 * smoothstep(.0, .75, VERTEX.y) ;
	lamp_light = INSTANCE_CUSTOM.w * (1. - smoothstep(.15, .85, VERTEX.y));
}

void fragment() {
	ALBEDO = tint;
	AO = inside;
	AO_LIGHT_AFFECT = .35;
	EMISSION = tint * lamp_color * lamp_light * lamps;
	FOG = vec4(haze, 1. - exp(-length(VERTEX) * haze_density));
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float wrapped = max(0., (facing + .25) / 1.25);
	DIFFUSE_LIGHT += wrapped * ATTENUATION * LIGHT_COLOR / PI;
}
