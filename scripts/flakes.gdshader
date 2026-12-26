shader_type spatial;
// Snowflakes and ice crystals. A box of flakes tiles the world and only the
// tile around the viewer is drawn, so flakes keep their place in the air
// while the skier passes through them. All motion happens here.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 extent = vec3(26., 14., 26.);
// Distance the air has carried a flake so far, wrapped by the caller.
uniform vec3 drift = vec3(0.);
uniform float size = .012;
uniform vec4 tint : source_color = vec4(1.);
uniform float twinkle = 0.;
uniform vec3 sun_direction = vec3(0., 1., 0.);
varying float alpha;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec3 eye = CAMERA_POSITION_WORLD;
	// Speeds are multiples of a fifth: the caller wraps drift by five boxes.
	float speed = .8 + .2 * floor(seed.w * 4.);
	vec3 p = seed.xyz * extent + drift * speed;
	float phase = seed.w * 91. + seed.x * 40.;
	p += vec3(sin(TIME * .9 + phase), 0., cos(TIME * .7 + phase)) * .16;
	vec3 middle = eye + vec3(0., extent.y * .22, 0.);
	vec3 local = (fract((p - middle) / extent + .5) - .5) * extent;
	vec3 at = middle + local;
	vec3 edge = abs(local) / extent * 2.;
	alpha = 1. - smoothstep(.7, 1., max(edge.x, max(edge.y, edge.z)));
	vec3 to_eye = eye - at;
	float far = length(to_eye);
	to_eye /= max(far, .001);
	alpha *= smoothstep(.7, 2., far);
	// Never smaller than about a pixel: fade instead, so flakes don't crawl.
	float wanted = size * (.6 + seed.y * .9);
	float drawn = max(wanted, far * .0016);
	alpha *= min(1., wanted / drawn);
	// Crystals tumble slowly and show when they mirror the sun.
	float roll = TIME * (.5 + seed.x) + phase;
	vec3 face = normalize(vec3(sin(roll) * .7, 1., cos(roll * .8) * .7));
	float mirror = smoothstep(.90, .995, dot(face, normalize(sun_direction + to_eye)));
	alpha *= mix(1., mirror, twinkle);
	vec3 right = normalize(cross(vec3(0., 1., 0.), to_eye));
	vec3 up = cross(to_eye, right);
	VERTEX = (VIEW_MATRIX * vec4(at + (right * VERTEX.x + up * VERTEX.y) * drawn, 1.)).xyz;
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * alpha * (1. - smoothstep(.35, 1., length(UV * 2. - 1.)));
}
