shader_type spatial;
// Shared by the rifle and the gloves. Vertex data selects paint, metal or wood.
uniform sampler2D figure : repeat_enable, filter_linear_mipmap;

void fragment() {
	vec3 paint = mix(pow((COLOR.rgb + .055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(.04045)));
	METALLIC = UV2.x;
	ROUGHNESS = UV2.y;
	if (COLOR.a > .01) {
		// Long, slightly wandering growth rings with short darker pores.
		float warp = texture(figure, vec2(UV.x * 1.7, UV.y * 5.)).r;
		float bend = texture(figure, vec2(UV.x * .6, UV.y * 2.)).r;
		float rings = fract(UV.y * 95. + warp * 2.6 + bend * 5.);
		float late = smoothstep(.15, .9, rings) * (1. - smoothstep(.9, 1., rings));
		float pores = smoothstep(.52, .75, texture(figure, vec2(UV.x * 7., UV.y * 110.)).r);
		vec3 wood = paint * mix(vec3(1.18, 1.14, 1.05), vec3(.56, .46, .40), late * .8);
		wood *= 1. - pores * .32;
		paint = mix(paint, wood * (.82 + .4 * bend), COLOR.a);
		ROUGHNESS += (late * .10 + pores * .2) * COLOR.a;
	}
	ALBEDO = paint;
}
