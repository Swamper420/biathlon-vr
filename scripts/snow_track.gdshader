shader_type spatial;
// Grooves that skis leave: the same snow, pressed and tilted, with a low lip on both sides.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
uniform float clock;
uniform float lifetime = 40.0;
varying float depth;
varying vec3 world_pos;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	// The mesh is flat, which leaves the Y axis free for birth and the
	// pressure at both ends.
	vec3 info = MODEL_MATRIX[1].xyz;
	float t = (clock - info.x) / lifetime;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	world_pos = at;
	NORMAL = vec3(0.0, 1.0, 0.0);
	depth = mix(info.y, info.z, UV.y) * (1.0 - smoothstep(0.35, 1.0, t)) * (1.0 - smoothstep(22.0, 48.0, distance(at, CAMERA_POSITION_WORLD)));
}

void fragment() {
	float side = (UV.x - 0.5) * 2.0;
	float across = abs(side);
	float jitter = (hash21(floor(world_pos.xz * 28.0)) - 0.5) * 0.06;
	float trough = 1.0 - smoothstep(0.28, 0.72 + jitter, across);
	float rim = smoothstep(0.54 + jitter, 0.78 + jitter, across) * (1.0 - smoothstep(0.78 + jitter, 1.0, across));
	vec3 local_n = normalize(vec3(-side * 0.55 * smoothstep(0.10, 0.5, across) * trough + side * 0.40 * rim, 1.0, 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(local_n, 0.0)).xyz);
	// The floor of the groove sees less of the sky.
	ALBEDO = mix(vec3(0.82, 0.83, 0.84), vec3(0.66, 0.69, 0.73), trough);
	ALPHA = depth * max(trough, rim * 0.62);
}
