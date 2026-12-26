shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Disturbed air behind the bullet: a pale capsule along -Z that never gets
// thinner than the eye can resolve, whichever way it is seen.

void vertex() {
	vec3 head = MODEL_MATRIX[3].xyz;
	float trail = length(MODEL_MATRIX[2].xyz);
	vec3 along = MODEL_MATRIX[2].xyz / trail;
	vec3 toward = CAMERA_POSITION_WORLD - head;
	float distance = length(toward);
	toward /= distance;
	float half_width = max(.004, distance * .0011);
	vec3 side = cross(along, toward);
	float edge_on = length(side);
	side = edge_on > .001 ? side / edge_on : normalize(cross(vec3(0., 1., 0.), toward));
	vec3 up = cross(toward, side);
	vec3 at = head + (VERTEX.y < 0. ? along * trail : vec3(0.));
	at += side * VERTEX.x * half_width + up * VERTEX.y * half_width;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.)).xyz;
}

void fragment() {
	float across = 1. - smoothstep(.1, 1., abs(UV.x * 2. - 1.));
	float tail = smoothstep(1., .0, UV.y);
	ALBEDO = mix(vec3(.46, .60, .78), vec3(1., .66, .22), tail * tail);
	ALPHA = across * tail * smoothstep(0., .12, UV.y) * .75;
}
