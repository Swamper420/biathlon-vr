// Scanned building materials, picked by layer. See scripts/surfaces.gd.
uniform sampler2DArray surface_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_detail : filter_linear_mipmap, repeat_enable;

const float PAINT = 0.;
const float SNOW = 6.;
const float METAL = 8.;
const float GLASS = 9.;
// Tiles per metre of each layer.
const float DENSITY[8] = {.9, .55, .45, .35, .30, .8, .40, .30};

struct Surface { vec3 albedo; vec3 normal; float rough; float metal; float ao; };

// Flat parts need one projection only: the axis they face.
Surface surface(vec3 at, vec3 normal, vec3 tint, float which, float near) {
	float layer = which > 7.5 ? 0. : which;
	vec3 side = abs(normal);
	vec2 uv;
	vec3 u_axis;
	vec3 v_axis;
	if (side.y > max(side.x, side.z)) {
		uv = at.xz; u_axis = vec3(1., 0., 0.); v_axis = vec3(0., 0., -1.);
	} else if (side.x > side.z) {
		uv = vec2(at.z, -at.y); u_axis = vec3(0., 0., 1.); v_axis = vec3(0., 1., 0.);
	} else {
		uv = vec2(at.x, -at.y); u_axis = vec3(1., 0., 0.); v_axis = vec3(0., 1., 0.);
	}
	uv *= DENSITY[int(layer)];
	vec3 grain = texture(surface_color, vec3(uv, layer)).rgb;
	vec3 detail = texture(surface_detail, vec3(uv, layer)).rgb;
	Surface s;
	s.albedo = tint * grain * 2.;
	vec2 slope = (detail.xy * 2. - 1.) * near;
	s.normal = normalize(normal + (u_axis * slope.x + v_axis * slope.y) * (layer == SNOW ? .55 : 1.));
	s.rough = clamp(detail.z, .25, 1.);
	s.metal = 0.;
	s.ao = clamp(.55 + grain.g * .9, 0., 1.);
	if (which == PAINT) {
		s.rough = mix(.38, .62, detail.z);
		s.albedo = tint * mix(vec3(1.), grain * 2., .55);
	} else if (which == METAL) {
		s.rough = mix(.35, .6, detail.z);
		s.metal = .85;
	} else if (which == GLASS) {
		s.albedo = tint * .05;
		s.rough = .06;
	}
	return s;
}

// Wind leaves snow on ledges in patches, never as an even coat.
void settle(inout Surface s, vec3 at, vec3 normal, float which) {
	if (which == SNOW || which == GLASS) {
		return;
	}
	float lumps = sin(at.x * 3.1 + sin(at.z * 2.3) * 1.7) * sin(at.z * 2.7 + sin(at.x * 1.9) * 1.3);
	float snow = smoothstep(.72, .90, normal.y) * smoothstep(-.35, .25, lumps + (s.ao - .8) * 1.5);
	s.albedo = mix(s.albedo, vec3(.84, .85, .86), snow * .92);
	s.rough = mix(s.rough, .9, snow);
	s.metal *= 1. - snow;
}
