shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, specular_disabled;
// Each instance flies its whole life on the GPU. Its basis is a payload:
// x = velocity, y = (first size, last size, shape), z = (birth, life, drag).
// Shapes: 0 soft cloud, 1 solid chunk.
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
	// Clouds ride the wind, crumbs arc under gravity.
	vec3 fall = shape == 1 ? vec3(0., -4.9 * age * age, 0.) : vec3(0.);
	vec3 at = MODEL_MATRIX[3].xyz + velocity * glide + seed.xyz * age + fall;
	vec3 toward = normalize(CAMERA_POSITION_WORLD - at);
	vec3 right = normalize(cross(vec3(0., 1., 0.), toward));
	vec3 up = cross(toward, right);
	float size = mix(kind.x, kind.y, 1. - pow(1. - clamp(t, 0., 1.), 2.2));
	size = max(size, shape == 1 ? distance(CAMERA_POSITION_WORLD, at) * .0007 : 0.);
	float spin = seed.w * (shape == 1 ? 1. + age * 9. : 1. + age * .4);
	vec2 corner = VERTEX.xy * size * ((t < 0. || t >= 1.) ? 0. : 1.);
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
	float fade = 1. - smoothstep(.32, 1., t);
	if (shape == 0) {
		// Billowing turbulent snow/smoke plume with sunlit top & cool shaded underside.
		float n1 = texture(turbulence, UV * .55 + seed.w * .37).r;
		float n2 = texture(turbulence, UV * 1.25 - seed.w * .19 + vec2(t * .12, -t * .08)).r;
		float billow = n1 * .68 + n2 * .32;
		float top_lit = smoothstep(-.75, .65, -p.y + (billow - .5) * .6);
		ALBEDO = mix(COLOR.rgb * vec3(.80, .85, .92), COLOR.rgb, top_lit);
		ALPHA = COLOR.a * fade * (1. - smoothstep(.22, .96, r + (billow - .5) * .95));
	} else {
		float edge = max(abs(p.x) * .9 + p.y * .35, max(-p.y * .9, abs(p.x) * .55 + abs(p.y) * .7));
		ALPHA = COLOR.a * (1. - smoothstep(.54, .72, edge)) * (1. - smoothstep(.78, 1., t));
	}
}
