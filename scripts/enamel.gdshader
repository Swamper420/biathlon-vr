shader_type spatial;
// Painted steel of the targets.
#include "res://scripts/haze.gdshaderinc"
#include "res://scripts/lamplight.gdshaderinc"
uniform vec3 paint : source_color = vec3(1.);
uniform bool painted = false;
varying vec3 lamp;

void vertex() {
	lamp = lamplight((MODEL_MATRIX * vec4(VERTEX, 1.)).xyz, normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz));
}

void fragment() {
	ALBEDO = painted ? paint * COLOR.rgb : paint;
	ROUGHNESS = .5;
	EMISSION = ALBEDO * lamp;
	FOG = aerial(normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.)).xyz), length(VERTEX));
}
