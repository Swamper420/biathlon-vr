shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;

void fragment() {
	vec2 p = UV - 0.5;
	vec2 drift = vec2(0., TIME * .09);
	float n = texture(turbulence,UV*.76 + drift).r;
	float wisp = texture(turbulence,UV*1.6 - drift).r;
	float edge = length(p) + .19*(n-.5) + .09*(wisp-.5);
	ALBEDO = mix(vec3(.20,.39,.62),vec3(1.,1.,1.),smoothstep(.26,.65,n*.65+wisp*.35));
	ALPHA = COLOR.a * (1.-smoothstep(.06,.43,edge)) * (.47 + wisp*.84);
}
