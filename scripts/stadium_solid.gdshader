shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Vertex-colored venue. UV holds emission weights for signs and floodlights.
uniform float windows = .3;
uniform float lamps = 0.;
uniform vec3 fill = vec3(0.);

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.;
	EMISSION = COLOR.rgb * (UV.x * windows + UV.y * lamps + fill);
}
