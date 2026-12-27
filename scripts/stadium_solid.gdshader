shader_type spatial;
// The venue. UV holds emission weights for signs and floodlights, UV2.x picks the scanned material.
#include "res://scripts/haze.gdshaderinc"
#include "res://scripts/surfaces.gdshaderinc"
#include "res://scripts/lamplight.gdshaderinc"

uniform float windows = .3;
uniform float lamps = 0.;
varying vec3 world;
varying vec3 world_normal;
varying flat float layer;
varying flat float swept;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
	layer = UV2.x;
	swept = UV2.y;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float far = length(VERTEX);
	Surface s = surface(world, n, COLOR.rgb, layer, 1. - smoothstep(25., 80., far));
	if (swept < .5) {
		settle(s, world, n, layer);
	}
	ALBEDO = s.albedo;
	ROUGHNESS = s.rough;
	METALLIC = s.metal;
	AO = s.ao;
	NORMAL = normalize((VIEW_MATRIX * vec4(s.normal, 0.)).xyz);
	EMISSION = COLOR.rgb * (UV.x * windows + UV.y * lamps * 3.)
		+ s.albedo * s.ao * lamplight(world, n) * (1. - .8 * smoothstep(4., 14., world.y));
	FOG = aerial(normalize(CAMERA_POSITION_WORLD - world), far);
}
