shader_type sky;

// Two samples of a seamless noise tile form thin, wind-swept cirrus.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 sky_color = mix(vec3(1.0, .76, .59), vec3(.13, .39, .74), smoothstep(.015,.39,h));
	sky_color = mix(sky_color, vec3(.016,.09,.26), smoothstep(.22,1.,h));
	vec2 uv = EYEDIR.xz * vec2(.15,.43) / (.22 + h);
	float streak = texture(clouds, uv).r * .73 + texture(clouds, uv * 2.3).r * .27;
	sky_color = mix(sky_color, vec3(1.,.96,.9), smoothstep(.53,.76,streak) * .68);
	if (LIGHT0_ENABLED) {
		float sun = max(dot(EYEDIR,LIGHT0_DIRECTION),0.);
		sky_color += vec3(1.,.73,.45) * (.38*pow(sun,14.) + 2.5*pow(sun,240.) + 5.*smoothstep(.9996,.9997,sun));
	}
	COLOR = mix(vec3(.39,.55,.77),sky_color,smoothstep(-.06,.02,EYEDIR.y));
}
