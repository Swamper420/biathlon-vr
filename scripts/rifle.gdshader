shader_type spatial;
// Everything held in the hands: gun steel, oiled walnut, polymer, glove leather and knit.
// COLOR.rgb = sRGB albedo, COLOR.a = amount of wood figure, UV = metres along the part,
// UV2 = metallic and roughness. Dielectrics rougher than .7 are leather, rougher than .8 are knit.

#include "res://scripts/lamplight.gdshaderinc"
uniform sampler2D figure : repeat_enable, filter_linear_mipmap;
uniform sampler2D weave : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 lamp;

void vertex() {
	COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	TANGENT = normalize(cross(NORMAL, vec3(0.31, 0.74, 0.60)));
	BINORMAL = cross(NORMAL, TANGENT);
	lamp = lamplight((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float metal = UV2.x;
	float rough = UV2.y;
	float wear = texture(figure, UV * 7.0).r;
	vec2 slope = vec2(0.0);

	if (COLOR.a > 0.01) {
		// Walnut: slow growth bands drawn out along the stock, open pores, hand-rubbed oil.
		float warp = texture(figure, vec2(UV.x * 0.9, UV.y * 3.0)).r;
		float band = 0.5 + 0.5 * sin((UV.y * 62.0 + warp * 7.0 + UV.x * 1.6) * 6.2832);
		float fine = texture(figure, vec2(UV.x * 3.2, UV.y * 95.0)).r;
		float pore = smoothstep(0.56, 0.74, texture(figure, vec2(UV.x * 7.0, UV.y * 170.0)).r);
		vec3 oiled = paint * mix(vec3(1.12, 1.08, 1.02), vec3(0.62, 0.56, 0.50), band * 0.55 + (fine - 0.5) * 0.9);
		paint = mix(paint, oiled * (1.0 - pore * 0.45) * (0.80 + 0.40 * warp), COLOR.a);
		rough = clamp(rough + 0.10 + pore * 0.25 + (wear - 0.5) * 0.18, 0.30, 0.85);
	} else if (metal > 0.30) {
		// Blasted and blued steel, a little polished where it is handled.
		float grain = texture(figure, vec2(UV.x * 40.0, UV.y * 40.0)).r - 0.5;
		rough = clamp(rough + 0.14 + (wear - 0.5) * 0.22 + grain * 0.10, 0.20, 0.80);
	} else if (rough > 0.70) {
		vec4 fibre = texture(weave, UV * (rough > 0.80 ? 17.0 : 11.0)) - 0.5;
		slope = rough > 0.80 ? fibre.xy * 1.2 : fibre.zw * 1.5;
		paint *= 0.86 + 0.28 * wear;
	} else {
		// Moulded polymer has a fine spark-eroded texture.
		rough = clamp(rough + (wear - 0.5) * 0.14, 0.12, 0.90);
		paint *= 0.94 + 0.12 * wear;
	}

	NORMAL = normalize(NORMAL + TANGENT * slope.x + BINORMAL * slope.y);
	ALBEDO = paint;
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = ALBEDO * lamp;
}
