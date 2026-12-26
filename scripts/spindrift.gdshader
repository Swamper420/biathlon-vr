shader_type spatial;
// A gust lifts loose powder off a bank and carries it along the ground.
// INSTANCE_CUSTOM: start time, lifetime, seed, strength.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.);
uniform vec3 gust = vec3(2., 0., 0.);
uniform float clock = 0.;
varying float alpha;
varying vec2 seed;

void vertex() {
	float t = clamp((clock - INSTANCE_CUSTOM.x) / INSTANCE_CUSTOM.y, 0., 1.);
	vec3 at = MODEL_MATRIX[3].xyz + gust * t * INSTANCE_CUSTOM.y;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float far = length(to_eye);
	vec3 right = normalize(cross(vec3(0., 1., 0.), to_eye));
	float grow = .55 + t * .9;
	VERTEX = (VIEW_MATRIX * vec4(at + right * VERTEX.x * 5.5 * grow + vec3(0., (VERTEX.y + .5) * 1.7 * grow, 0.), 1.)).xyz;
	alpha = INSTANCE_CUSTOM.w * smoothstep(0., .25, t) * (1. - smoothstep(.45, 1., t)) * smoothstep(3., 9., far) * (1. - smoothstep(35., 60., far));
	seed = vec2(INSTANCE_CUSTOM.z * 7.1 - t * .5, INSTANCE_CUSTOM.z * 3.3 + t * .12);
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float puff = texture(grain, UV * vec2(.55, .22) + seed).r * .65 + texture(grain, UV * vec2(1.3, .5) + seed * 1.7).r * .35;
	float body = (1. - smoothstep(.2, 1., abs(p.x))) * smoothstep(-1., -.1, p.y) * smoothstep(0., .45, UV.y) * smoothstep(1., .7, UV.y);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * alpha * body * smoothstep(.40, .72, puff);
}
