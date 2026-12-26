shader_type spatial;
// Vertex-colored alpine scenery (chalets, rocks, poles, lamps).
// Zero alpha marks window panes and lamp heads, which glow warmly after dark.
render_mode specular_disabled;

uniform vec3 haze : source_color = vec3(.6, .75, .95);
uniform float haze_density = .0025;
uniform float lamps = 0.;

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * (1. - COLOR.a) * (0.25 + lamps * 1.65);
	FOG = vec4(haze, 1. - exp(-length(VERTEX) * haze_density));
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float wrapped = max(0., (facing + .18) / 1.18);
	// Soft cool snow/sky bounce in shaded facets so timber & granite never look muddy.
	vec3 bounce = vec3(0.68, 0.80, 0.96) * (1. - wrapped) * 0.08;
	DIFFUSE_LIGHT += (vec3(wrapped) + bounce) * ATTENUATION * LIGHT_COLOR / PI;
}
