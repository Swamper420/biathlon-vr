shader_type spatial;
// Chalets, rocks, poles and lamps around the lap. UV.x picks the scanned material.
// Zero alpha marks window panes and lamp heads, which only light up after dark.
#include "res://scripts/haze.gdshaderinc"
#include "res://scripts/surfaces.gdshaderinc"
#include "res://scripts/lamplight.gdshaderinc"

uniform float lamps = 0.;
varying vec3 world;
varying vec3 world_normal;
varying flat float layer;

void vertex() {
	world = VERTEX;
	world_normal = NORMAL;
	layer = UV.x;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float far = length(VERTEX);
	Surface s = surface(world, n, COLOR.rgb, layer, 1. - smoothstep(25., 80., far));
	settle(s, world, n, layer);
	float lamp = 1. - step(.5, COLOR.a);
	ALBEDO = mix(s.albedo, vec3(.02), lamp);
	ROUGHNESS = mix(s.rough, .08, lamp);
	METALLIC = s.metal * (1. - lamp);
	AO = s.ao;
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(s.normal, n, lamp), 0.)).xyz);
	EMISSION = COLOR.rgb * lamp * min(lamps, 1.) * 1.6 + ALBEDO * s.ao * lamplight(world, n);
	FOG = aerial(normalize(CAMERA_POSITION_WORLD - world), far);
}
