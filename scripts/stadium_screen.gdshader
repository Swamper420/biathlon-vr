shader_type spatial;
render_mode unshaded;
// Viewport textures have no mipmaps. Four taps inside the pixel footprint keep
// a distant board steady while the head moves.
uniform sampler2D page : source_color, filter_linear, repeat_disable;

void fragment() {
	vec2 a = dFdx(UV) * .25;
	vec2 b = dFdy(UV) * .25;
	ALBEDO = (texture(page, UV + a + b).rgb + texture(page, UV + a - b).rgb
		+ texture(page, UV - a + b).rgb + texture(page, UV - a - b).rgb) * .25;
}
