shader_type spatial;
// Every flake is written once when it leaves the snow. Its flight is a closed
// form of the age, so airborne powder costs the CPU nothing.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, skip_vertex_transform, vertex_lighting;
uniform float clock;
uniform vec3 head;
varying float density;
varying float shape;
varying float height;

void vertex() {
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec3 info = MODEL_MATRIX[1].xyz; // birth, life, size
	vec3 look = MODEL_MATRIX[2].xyz; // fall, seed, opacity
	float age = clock - info.x;
	float t = age / info.y;
	vec3 at = MODEL_MATRIX[3].xyz + velocity * (1.0 - exp(-3.2 * age)) / 3.2;
	at.y = max(at.y - look.x * age * age, MODEL_MATRIX[3].y - 0.03);
	vec3 gaze = head - at;
	float away = length(gaze);
	gaze /= max(away, 0.001);
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), gaze) + vec3(0.0001, 0.0, 0.0));
	vec3 y = cross(gaze, x);
	float turn = look.y * 6.28;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy;
	float alive = step(0.0, age) * step(t, 1.0);
	height = corner.y;
	at += (x * corner.x + y * corner.y) * info.z * (0.45 + 1.5 * sqrt(clamp(t, 0.0, 1.0))) * alive;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	// Never let powder gather in front of the headset.
	density = look.z * (1.0 - t) * smoothstep(0.0, 0.08, t) * smoothstep(0.8, 1.9, away) * alive;
	shape = look.y * 40.0;
}

void fragment() {
	vec2 p = UV - 0.5;
	float around = atan(p.y, p.x);
	float r = length(p) * (2.0 + 0.24 * sin(around * 3.0 + shape) + 0.16 * sin(around * 5.0 - shape));
	float soft = 1.0 - smoothstep(0.1, 1.0, r);
	// Shaded undersides keep white powder readable against white snow.
	ALBEDO = mix(vec3(0.66, 0.71, 0.78), vec3(0.88, 0.89, 0.90), smoothstep(-0.35, 0.2, height));
	ALPHA = density * soft * soft;
}
