shader_type spatial;
// Shared by the rifle and the gloves. Vertex data selects paint, metal or wood.
uniform sampler2D figure : repeat_enable, filter_linear_mipmap;

void fragment() {
	vec3 paint = mix(pow((COLOR.rgb + .055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(.04045)));
	float metal = UV2.x;
	float rough = UV2.y;
	if (COLOR.a > .01) {
		// Laminated Scandinavian birch/walnut grain: flowing growth rings, fine pores & satin oil sheen.
		float warp = texture(figure, vec2(UV.x * 1.7, UV.y * 5.0)).r;
		float bend = texture(figure, vec2(UV.x * 0.55, UV.y * 2.1)).r;
		float rings = fract(UV.y * 92.0 + warp * 2.8 + bend * 5.2);
		float late = smoothstep(0.14, 0.88, rings) * (1.0 - smoothstep(0.88, 1.0, rings));
		float pores = smoothstep(0.50, 0.76, texture(figure, vec2(UV.x * 7.5, UV.y * 115.0)).r);
		// Subtle warm laminated ply sheen along the stock contour.
		float ply = 0.5 + 0.5 * sin(UV.y * 38.0 + warp * 1.4);
		vec3 light_wood = paint * vec3(1.22, 1.15, 1.02);
		vec3 dark_wood = paint * vec3(0.52, 0.41, 0.34);
		vec3 wood = mix(light_wood, dark_wood, late * 0.82);
		wood *= mix(0.94, 1.06, ply) * (1.0 - pores * 0.30);
		paint = mix(paint, wood * (0.84 + 0.36 * bend), COLOR.a);
		rough += (late * 0.08 + pores * 0.18 - 0.04) * COLOR.a;
	} else if (metal > 0.45) {
		// Fine brushed blued-steel / anodized aluminum grain along the barrel axis.
		float brush = texture(figure, vec2(UV.x * 18.0, UV.y * 2.5)).r - 0.5;
		paint *= 1.0 + brush * 0.10;
		rough = clamp(rough + brush * 0.07, 0.12, 0.85);
	}
	// Subtle Fresnel rim sheen makes machined metal & oiled stock edges pop in VR.
	float ndv = max(dot(NORMAL, VIEW), 0.0);
	float rim = pow(1.0 - ndv, 3.2);
	SPECULAR = mix(0.45, 0.85, metal);
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.08, 0.96);
	ALBEDO = paint;
	EMISSION = mix(vec3(0.03, 0.04, 0.06), vec3(0.11, 0.14, 0.19), metal) * rim * (0.35 + 0.65 * (1.0 - rough));
}
