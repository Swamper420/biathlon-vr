shader_type spatial;
// Ski grooves receive ambient light only, so they read as thin shadows cut
// into the snow by day and night. Mobile cannot multiply blend correctly.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
uniform float clock;
uniform float lifetime = 40.0;
varying float depth;

void vertex() {
	// The mesh is flat, which leaves the Y axis free for birth and the
	// pressure at both ends.
	vec3 info = MODEL_MATRIX[1].xyz;
	float t = (clock - info.x) / lifetime;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	depth = mix(info.y, info.z, UV.y) * (1.0 - smoothstep(0.35, 1.0, t)) * (1.0 - smoothstep(22.0, 48.0, distance(at, CAMERA_POSITION_WORLD)));
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float across = abs(UV.x - 0.5) * 2.0;
	// Cool-blue shadowed ski trough with crisp sunlit snow lip along the outer rim.
	float trough = 1.0 - smoothstep(0.32, 0.72, across);
	float rim = smoothstep(0.55, 0.80, across) * (1.0 - smoothstep(0.80, 1.0, across));
	ALBEDO = mix(vec3(0.42, 0.58, 0.80), vec3(0.92, 0.96, 1.0), rim * 0.85);
	ALPHA = depth * max(trough, rim * 0.55);
}

void light() {
	DIFFUSE_LIGHT += vec3(0.0);
}
