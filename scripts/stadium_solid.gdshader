shader_type spatial;
render_mode specular_disabled;
// Vertex-colored Nordic venue. UV holds emission weights for signs and floodlights.
uniform float windows = .3;
uniform float lamps = 0.;
uniform vec3 fill = vec3(0.);

void fragment() {
	float ndv = max(dot(NORMAL, VIEW), 0.0);
	float rim = pow(1.0 - ndv, 3.5);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	// Subtle sky-tinted rim sheen gives beveled timber, steel & painted fascia crisp depth.
	EMISSION = COLOR.rgb * (UV.x * windows + UV.y * lamps + fill) + vec3(0.05, 0.07, 0.10) * rim;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float wrapped = max(0.0, (facing + 0.16) / 1.16);
	vec3 bounce = vec3(0.70, 0.82, 0.96) * (1.0 - wrapped) * 0.07;
	DIFFUSE_LIGHT += (vec3(wrapped) + bounce) * ATTENUATION * LIGHT_COLOR / PI;
}
