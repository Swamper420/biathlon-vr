shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// The trace of a match bullet: the air it disturbs, seen as a faint pale streak from behind the sights.

void vertex() {
	vec3 head = MODEL_MATRIX[3].xyz;
	float trail = length(MODEL_MATRIX[2].xyz);
	vec3 along = MODEL_MATRIX[2].xyz / max(trail, 0.0001);
	vec3 toward = CAMERA_POSITION_WORLD - head;
	float dist = length(toward);
	toward /= max(dist, 0.0001);
	float half_width = max(.0055, dist * .00135);
	vec3 side = cross(along, toward);
	float edge_on = length(side);
	side = edge_on > .001 ? side / edge_on : normalize(cross(vec3(0., 1., 0.), toward));
	vec3 up = cross(toward, side);
	vec3 at = head + (VERTEX.y < 0. ? along * trail : vec3(0.));
	at += side * VERTEX.x * half_width + up * VERTEX.y * half_width;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.)).xyz;
}

void fragment() {
	float radial = abs(UV.x * 2. - 1.);
	float core = 1. - smoothstep(.0, .42, radial);
	float halo = 1. - smoothstep(.08, 1., radial);
	float tail = smoothstep(1., .0, UV.y);
	float nose = smoothstep(0., .08, UV.y);

	ALBEDO = vec3(.62, .64, .66);
	ALPHA = (halo * .10 + core * .10) * tail * nose;
}
