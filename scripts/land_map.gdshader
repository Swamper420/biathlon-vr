shader_type canvas_item;
// Top view of the valley, rendered once per weather preset. Red collects the
// shadows of the forest beyond the shadow map, green the pools under lamps.
render_mode blend_add, unshaded;

// Shadow displacement in pixels per metre of height.
uniform vec2 shade = vec2(4., 0.);
varying flat vec4 thing;

void vertex() {
	// thing: height in metres, radius in pixels, kind, strength.
	thing = INSTANCE_CUSTOM;
	if (thing.z < .5) {
		vec2 along = shade * thing.x;
		vec2 side = normalize(vec2(-shade.y, shade.x)) * thing.y * 1.25;
		VERTEX = along * (UV.y * 1.06 - .03) + side * (UV.x * 2. - 1.);
	} else {
		VERTEX = (UV * 2. - 1.) * thing.y;
	}
}

void fragment() {
	vec3 mark = vec3(0.);
	if (thing.z < .5) {
		float crown = (1. - UV.y) * .8;
		float soft = .08 + .22 * UV.y;
		mark.r = smoothstep(crown + soft, crown - soft * .5, abs(UV.x * 2. - 1.)) * (1. - .45 * UV.y);
	} else {
		float d = length(UV * 2. - 1.);
		mark.g = pow(max(0., 1. - d * d), 1.6);
	}
	COLOR = vec4(mark * thing.w, 1.);
}
