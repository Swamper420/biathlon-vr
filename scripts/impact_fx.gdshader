shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, specular_disabled;
// Each instance flies its whole life on the GPU. Its basis is a payload:
// x = velocity, y = (first size, last size, shape), z = (birth, life, drag).
// Shapes: 0 soft cloud, 1 solid chunk, 2 expanding ring, 3 glowing streak.
uniform float now;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
varying flat vec4 seed;
varying flat float t;
varying flat int shape;

void vertex() {
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec3 kind = MODEL_MATRIX[1].xyz;
	vec3 timing = MODEL_MATRIX[2].xyz;
	seed = INSTANCE_CUSTOM;
	shape = int(kind.z + .5);
	float age = now - timing.x;
	t = age / timing.y;
	float glide = (1. - exp(-timing.z * age)) / timing.z;
	// Clouds ride the wind, fragments fall.
	vec3 fall = (shape == 1 || shape == 3) ? vec3(0., -4.9 * age * age, 0.) : vec3(0.);
	vec3 at = MODEL_MATRIX[3].xyz + velocity * glide + seed.xyz * age + fall;
	vec3 toward = normalize(CAMERA_POSITION_WORLD - at);
	vec3 right = normalize(cross(vec3(0., 1., 0.), toward));
	vec3 up = cross(toward, right);
	float size = mix(kind.x, kind.y, 1. - pow(1. - clamp(t, 0., 1.), 2.2));
	// Fragments stay a visible speck at 50 m.
	size = max(size, (shape == 1 || shape == 3) ? distance(CAMERA_POSITION_WORLD, at) * .0013 : 0.);
	float spin = seed.w * (shape == 1 ? 1. + age * 9. : 1. + age * .4);
	if (shape == 3) {
		vec3 heading = velocity * exp(-timing.z * age) + vec3(0., -9.8 * age, 0.);
		vec2 lean = vec2(dot(heading, right), dot(heading, up));
		spin = atan(lean.y, lean.x);
	}
	vec2 corner = VERTEX.xy * size * ((t < 0. || t >= 1.) ? 0. : 1.);
	corner.y *= shape == 3 ? .22 : 1.;
	corner = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * corner;
	VERTEX = (VIEW_MATRIX * vec4(at + right * corner.x + up * corner.y, 1.)).xyz;
	// Light clouds as round volumes seen from this side.
	NORMAL = normalize((VIEW_MATRIX * vec4(toward * .5 + vec3(0., .85, 0.), 0.)).xyz);
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float r = length(p);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.;
	float fade = 1. - smoothstep(.35, 1., t);
	if (shape == 0) {
		float n = texture(turbulence, UV * .55 + seed.w * .37).r;
		ALPHA = COLOR.a * fade * (1. - smoothstep(.25, .95, r + (n - .5) * .9));
	} else if (shape == 1) {
		float edge = max(abs(p.x) * .9 + p.y * .35, max(-p.y * .9, abs(p.x) * .55 + abs(p.y) * .7));
		ALPHA = COLOR.a * (1. - smoothstep(.55, .72, edge)) * (1. - smoothstep(.8, 1., t));
	} else if (shape == 2) {
		float band = 1. - smoothstep(.0, .20, abs(r - .78));
		ALPHA = COLOR.a * band * (1. - t) * (1. - t);
	} else {
		ALPHA = COLOR.a * fade * (1. - smoothstep(.2, 1., r));
		EMISSION = COLOR.rgb * 1.6 * (1. - t);
	}
}
