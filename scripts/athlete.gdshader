shader_type spatial;
// Racers. UV is the unrolled garment in metres, so knit and creases follow the body.
// UV2.x = kind + roughness: 0 moulded, 1 knit, 2 leather, 3 metal, 4 skin. UV2.y = how much the cloth creases there.

#include "res://scripts/lamplight.gdshaderinc"
uniform sampler2D weave : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D folds : repeat_enable, filter_linear_mipmap;

varying flat vec2 finish;

varying vec3 lamp;

void vertex() {
	COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	finish = vec2(floor(UV2.x), fract(UV2.x));
	TANGENT = normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL) + vec3(1e-4, 0.0, 0.0));
	BINORMAL = cross(NORMAL, TANGENT);
	lamp = lamplight((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
}

void fragment() {
	vec3 crease = texture(folds, UV * 2.2).rgb;
	vec4 fine = texture(weave, UV * 15.0) - 0.5;
	bool cloth = finish.x == 1.0;
	vec2 slope = vec2(0.0);
	float rough = finish.y;
	ALBEDO = COLOR.rgb;
	if (cloth) {
		slope = (crease.xy - 0.5) * UV2.y * 1.15 + fine.xy * 0.9;
		ALBEDO *= 0.90 + 0.20 * crease.b;
		rough += (crease.b - 0.5) * 0.16;
	} else if (finish.x == 2.0) {
		slope = fine.zw * 1.0 + (crease.xy - 0.5) * 0.25;
	} else if (finish.x == 4.0) {
		slope = fine.zw * 0.35;
		// Cold air reddens skin in patches.
		ALBEDO *= mix(vec3(1.0), vec3(1.04, 0.86, 0.84), smoothstep(0.35, 0.75, crease.b));
	} else {
		rough += (crease.b - 0.5) * 0.12;
	}
	vec3 normal = NORMAL + (TANGENT * slope.x - BINORMAL * slope.y);
	NORMAL = normalize(normal);
	ROUGHNESS = clamp(rough, 0.05, 0.95);
	METALLIC = finish.x == 3.0 ? 0.9 : 0.0;
	SPECULAR = finish.x == 4.0 ? 0.36 : 0.5;
	EMISSION = ALBEDO * lamp;
}
