shader_type spatial;
// Vertex-colored scenery. Zero alpha marks window panes and lamp heads,
// which light up after dark.
render_mode specular_disabled;

uniform float lamps = 0.;

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * (1. - COLOR.a) * lamps * 1.6;
}
