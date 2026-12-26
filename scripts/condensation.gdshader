shader_type spatial;
// Lit like the snow, so breath glows in the sun and stays dim at night.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, vertex_lighting;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
varying float seed;

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.381);
	NORMAL = (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec2 p = UV - 0.5;
	// Broad noise bends the outline. Both falloffs are wide, so no edge shows.
	float wisp = texture(turbulence, UV * 0.42 + seed).r;
	float body = 1.0 - smoothstep(0.0, 0.5, length(p) + 0.16 * (wisp - 0.5));
	float hollow = mix(0.55, 1.0, texture(turbulence, UV * 0.7 - seed).r);
	ALBEDO = mix(vec3(0.40, 0.56, 0.84), vec3(0.98, 0.99, 1.0), smoothstep(0.60, 0.90, hollow));
	ALPHA = COLOR.a * body * body * hollow;
}
