shader_type spatial;
// Spruces and larches near the player, built from cards with scanned twigs.
// COLOR: light that reaches this part of the crown, sway, 1 on needles and 0 on bark, spare.
// INSTANCE_CUSTOM: snow load, hue, height in metres, light from the nearest lamp.
// bake_mode writes the impostors of tools/bake_trees.gd instead of shading.
render_mode specular_disabled, cull_disabled;
#include "res://scripts/haze.gdshaderinc"

uniform sampler2D branch_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D branch_shape : filter_linear_mipmap, repeat_enable;
uniform vec3 lamp_color : source_color = vec3(1., .82, .60);
uniform float lamps = 0.;
uniform float wind = .3;
uniform int bake_mode = 0;
uniform vec3 bake_right = vec3(1., 0., 0.);
uniform vec3 bake_toward = vec3(0., 0., 1.);

varying vec3 world;
varying flat vec4 tree;
varying float leaf;
varying float melt;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = root.x * .31 + root.z * .23;
	float gust = sin(TIME * .9 + phase) * .6 + sin(TIME * 2.1 + phase * 2.7) * .25 + .4;
	float flutter = sin(TIME * 3.1 + phase * 4.1 + VERTEX.x * 21. + VERTEX.y * 13.) * COLOR.g;
	if (bake_mode == 0) {
		vec3 lean = vec3(1., 0., .35) * gust * wind * .006 * INSTANCE_CUSTOM.z * VERTEX.y * VERTEX.y;
		float scale_sq = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), .001);
		VERTEX.xz += (vec4(lean, 0.) * MODEL_MATRIX).xz / scale_sq;
		VERTEX.y += flutter * wind * .006;
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	tree = INSTANCE_CUSTOM;
}

void fragment() {
	if (bake_mode > 0 && world.y < NODE_POSITION_WORLD.y - .012) {
		discard;
	}
	vec4 needles = texture(branch_color, UV);
	vec3 shape = texture(branch_shape, UV).rgb;
	leaf = COLOR.b;
	float load = bake_mode > 0 ? .5 : tree.x;
	vec3 normal = normalize(NORMAL);
	// Snow lies on the upper side only.
	vec3 up = (VIEW_MATRIX * vec4(0., 1., 0., 0.)).xyz;
	float level = dot(normal, up);
	float edge = mix(.74, .30, load);
	float snow = smoothstep(edge - .07, edge + .07, shape.b) * smoothstep(.08, .34, level) * leaf;
	// The trunk catches drifting snow on one side.
	float alpha = max(needles.a, snow);
	vec3 slope = vec3(shape.xy * 2. - 1., 0.);
	vec3 bent = normalize(normal + (TANGENT * slope.x + BINORMAL * slope.y) * mix(.9, .75, leaf) * (FRONT_FACING ? 1. : -1.));
	float mip = textureQueryLod(branch_color, UV).x;
	// Thin needles fade out in smaller mipmaps. Keep their coverage.
	alpha *= 1. + max(0., mip) * .28;

	vec3 color = needles.rgb * mix(vec3(.74, .86, .96), vec3(1.02, .96, .84), tree.y);
	color = mix(color * mix(1., .85, leaf), vec3(.83, .84, .85), snow);
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = .42;
	ALPHA_ANTIALIASING_EDGE = .25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(branch_color, 0));
	NORMAL = bent;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = .35;
	melt = snow;
	float far = length(VERTEX);
	if (bake_mode == 0) {
		ALBEDO = color;
		EMISSION = color * lamp_color * tree.w * lamps * .25 * (1. - smoothstep(.15, .85, (world.y - NODE_POSITION_WORLD.y) / 14.));
		FOG = aerial(normalize(CAMERA_POSITION_WORLD - world), far);
	} else {
		ALBEDO = vec3(0.);
		AO = 0.;
		FOG = vec4(0.);
		vec3 facing = (INV_VIEW_MATRIX * vec4(bent, 0.)).xyz;
		vec3 data = vec3(dot(facing, bake_right) * .5 + .5, facing.y * .5 + .5, clamp(shape.b * smoothstep(-.05, .35, level) * leaf, 0., 1.));
		vec3 plain = needles.rgb * mix(.45, 1., COLOR.r);
		EMISSION = bake_mode == 1 ? plain : pow(data, vec3(2.2));
	}
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	// Needles let light around and through them. Snow barely does.
	float soft = mix(.35, .08, max(melt, 1. - leaf));
	float lit = max(0., (facing + soft) / (1. + soft));
	float through = pow(max(dot(-VIEW, LIGHT), 0.), 4.) * .35 * leaf * (1. - melt);
	DIFFUSE_LIGHT += (lit + through) * ATTENUATION * LIGHT_COLOR / PI;
}
