shader_type spatial;
// Trees out to a kilometre. One card each, cut close to the outline of its kind and turned to the eye, showing the two nearest of eight views
// that tools/bake_trees.gd rendered of the near mesh. With cast set it faces the sun and throws the shadow.
// INSTANCE_CUSTOM: snow load, hue, kind, light from the nearest lamp.
// The sun's shadow map ends before the cards begin.
render_mode specular_disabled, cull_disabled, skip_vertex_transform, shadows_disabled;
#include "res://scripts/haze.gdshaderinc"

uniform sampler2D views_color : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D views_shape : filter_linear_mipmap, repeat_disable;
uniform sampler2D sunlight : filter_linear_mipmap;
uniform vec3 shadow_map = vec3(0.);
uniform vec3 lamp_color : source_color = vec3(1., .82, .60);
uniform float lamps = 0.;
uniform bool cast = false;
// The near mesh covers everything up to here, fading over the last metres.
uniform float near_end = 30.;
const float FADE = 5.;
// Half width of each kind at the top, the middle and the root, as a share of the baked cell.
const vec3 SPAN[4] = { vec3(.16, .56, .74), vec3(.16, .54, .65), vec3(.14, .59, .90), vec3(.30, .92, 1.) };

varying vec4 frames;
varying vec3 mixing; // Blend of the two views, presence, height.
varying flat vec4 tree;
varying flat float boost; // Coverage lost in small mipmaps.
varying vec3 right;
varying vec3 toward;
varying vec3 world;
varying float sunlit;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 span = SPAN[int(INSTANCE_CUSTOM.z + .5)];
	if (VERTEX.z > .5) {
		// The farthest cards have no middle row.
		span.x = max(span.x, 2. * span.y - span.z);
		span.y = (span.x + span.z) * .5;
	}
	float wide = UV.y < .5 ? mix(span.x, span.y, UV.y * 2.) : mix(span.y, span.z, UV.y * 2. - 1.);
	VERTEX.x *= wide;
	UV.x = .5 + (UV.x - .5) * wide;
	vec3 to_eye = cast ? sun_toward : CAMERA_POSITION_WORLD - root;
	float far = distance(CAMERA_POSITION_WORLD.xz, root.xz);
	toward = normalize(vec3(to_eye.x, 0., to_eye.z) + vec3(0., 0., 1e-5));
	right = vec3(toward.z, 0., -toward.x);
	float girth = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	float presence = cast ? 1. : smoothstep(near_end - FADE, near_end, far);
	// A flat card stands in for a round crown, so lean it back when seen from above.
	world = root + right * VERTEX.x * girth + vec3(0., VERTEX.y * tall, 0.);
	if (presence <= 0.) {
		world = root;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(toward, 0.)).xyz;
	vec3 axis = MODEL_MATRIX[0].xyz / girth;
	float turn = fract((atan(toward.x, toward.z) - atan(-axis.z, axis.x)) / TAU + 1.) * 8.;
	float first = floor(turn);
	vec2 cell = vec2(1. / 8., 1. / 4.);
	vec2 inside = clamp(UV, .004, .996);
	frames = vec4((vec2(mod(first, 8.), INSTANCE_CUSTOM.z) + inside) * cell, (vec2(mod(first + 1., 8.), INSTANCE_CUSTOM.z) + inside) * cell);
	mixing = vec3(smoothstep(.3, .7, turn - first), presence, VERTEX.y);
	mixing.z = 1. - UV.y;
	tree = INSTANCE_CUSTOM;
	float texels = 256. / (.52 * girth) * far * 2. / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	boost = 1. + max(0., log2(max(texels, 1.))) * .22;
	sunlit = 1.;
	vec2 out_there = root.xz - vec2(0., 47.8);
	float r = length(out_there);
	if (r > 200.) {
		// Whole trees stand in the shadow of a mountain. The map also holds the shade of the forest itself.
		float open = dot(textureLod(sunlight, .5 + .5 * out_there / r * sqrt(r / 12500.), 2.).rgb, shadow_map);
		sunlit = mix(1., smoothstep(.0, .5, open + .1 * VERTEX.y), step(.5, dot(shadow_map, vec3(1.))));
	}
}

void fragment() {
	// Most cards face near enough to one of the baked views to need only that one.
	bool single = mixing.x < .01 || mixing.x > .99 || length(VERTEX) > 400.;
	vec2 main_view = mixing.x > .5 ? frames.zw : frames.xy;
	vec4 color = texture(views_color, main_view);
	if (!single) {
		color = mix(texture(views_color, frames.xy), texture(views_color, frames.zw), mixing.x);
	}
	ALPHA = clamp(color.a * boost, 0., 1.) * mixing.y;
	ALPHA_SCISSOR_THRESHOLD = cast ? .35 : .45;
	ALPHA_ANTIALIASING_EDGE = .25;
	ALPHA_TEXTURE_COORDINATE = frames.xy * vec2(textureSize(views_color, 0));
	if (!cast) {
		vec3 shape = texture(views_shape, main_view).rgb;
		if (!single) {
			shape = mix(texture(views_shape, frames.xy).rgb, texture(views_shape, frames.zw).rgb, mixing.x);
		}
		vec2 lean = shape.xy * 2. - 1.;
		vec3 n = right * lean.x + vec3(0., lean.y, 0.) + toward * sqrt(max(.05, 1. - dot(lean, lean)));
		float edge = mix(.78, .22, tree.x);
		float snow = smoothstep(edge - .16, edge + .16, shape.b);
		vec3 needles = color.rgb / max(color.a, .3) * mix(vec3(.74, .86, .96), vec3(1.02, .96, .84), tree.y);
		ALBEDO = mix(needles, vec3(.83, .84, .85), snow);
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
		AO = .45 + .55 * mixing.z;
		AO_LIGHT_AFFECT = .2;
		float far = length(VERTEX);
		EMISSION = ALBEDO * lamp_color * tree.w * lamps * .25 * (1. - mixing.z);
		FOG = aerial(normalize(CAMERA_POSITION_WORLD - world), far);
	}
}

void light() {
	float lit = max(0., (dot(NORMAL, LIGHT) + .22) / 1.22);
	float through = pow(max(dot(-VIEW, LIGHT), 0.), 4.) * .15;
	DIFFUSE_LIGHT += (lit + through) * ATTENUATION * sunlit * LIGHT_COLOR / PI;
}
