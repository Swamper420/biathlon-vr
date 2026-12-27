shader_type spatial;
// The real valley from 200 m to 12 km out. Shape, forest, rock and mountain shadows come from the
// maps of tools/bake_valley.py, whose radius grows with the square root of the distance.
render_mode specular_disabled, shadows_disabled;
#include "res://scripts/haze.gdshaderinc"

uniform sampler2D relief : filter_linear_mipmap_anisotropic;
uniform sampler2D cover : filter_linear_mipmap_anisotropic;
uniform sampler2D sunlight : filter_linear_mipmap;
uniform sampler2D rock : filter_linear_mipmap_anisotropic, repeat_enable, source_color;
// Which channel of the sunlight map holds this preset.
uniform vec3 preset = vec3(1., 0., 0.);
const float RADIUS = 12500.;
const float CENTER = 47.8;

varying vec3 world;
varying float sunlit;

void vertex() {
	world = VERTEX;
	NORMAL = vec3(0., 1., 0.);
}

void fragment() {
	vec2 p = world.xz - vec2(0., CENTER);
	float r = length(p);
	vec2 uv = .5 + .5 * p / r * sqrt(r / RADIUS);
	vec3 shape = texture(relief, uv).rgb;
	vec3 land = texture(cover, uv).rgb;
	sunlit = mix(1., dot(texture(sunlight, uv).rgb, preset), step(.5, dot(preset, vec3(1.))));

	vec2 tilt = (shape.xy - .5) * 2.;
	vec3 n = vec3(tilt.x, sqrt(max(.02, 1. - dot(tilt, tilt))), tilt.y);
	// Scanned rock projected from the side it faces.
	vec2 side = abs(tilt) + .001;
	float pick = smoothstep(.4, .6, side.x / (side.x + side.y));
	vec3 stone = mix(texture(rock, world.xy * .0072).rgb, texture(rock, world.zy * .0072 + .37).rgb, pick);
	float grain = dot(stone, vec3(.33));
	float bare = smoothstep(.30, .62, land.g + (grain - .30) * .55);
	vec3 gneiss = vec3(.20, .192, .182) * clamp(grain * 3.4, .25, 2.2);
	// Speckles of snow between and on the trees.
	float fleck = texture(rock, world.xz * .031).g;
	float woods = smoothstep(.15, .75, land.r);
	float gaps = smoothstep(.42, .72, fleck + (.35 - land.b) * .6) * .55;
	vec3 needles = mix(vec3(.030, .038, .030), vec3(.30, .32, .34), gaps * .55);
	vec3 snow = vec3(.84, .85, .86);
	vec3 color = mix(mix(snow, gneiss, bare), needles, woods);
	n = normalize(n + vec3(grain - .3, 0., fleck - .3) * bare * .8);

	ALBEDO = color;
	AO = shape.b * mix(1., .55 + .45 * land.b * 2., woods);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	vec3 to_eye = CAMERA_POSITION_WORLD - world;
	float far = length(to_eye);
	FOG = aerial(to_eye / far, far);
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.) * sunlit * LIGHT_COLOR / PI;
}
