shader_type spatial;
// Glow of frozen air around the trail lamps, facing the midpoint of the eyes.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 lamp_color : source_color = vec3(1., .82, .60);
uniform float lamps = 0.;
uniform float haze_density = .0025;
varying float fade;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float far = length(to_eye);
	to_eye /= max(far, .001);
	vec3 right = normalize(cross(vec3(0., 1., 0.), to_eye));
	vec3 up = cross(to_eye, right);
	VERTEX = (VIEW_MATRIX * vec4(at + (right * VERTEX.x + up * VERTEX.y) * (1. + haze_density * 40.) + to_eye * .3, 1.)).xyz;
	fade = exp(-far * haze_density) * smoothstep(1., 4., far);
}

void fragment() {
	float d = length(UV * 2. - 1.);
	float core = exp(-d * d * 60.) * .8 + pow(max(0., 1. - d), 3.) * .30;
	ALBEDO = lamp_color * core * fade * lamps;
}
