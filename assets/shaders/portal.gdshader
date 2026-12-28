shader_type spatial;
// Le tourbillon du portail : deux spirales de brume qui s'enfoncent vers le centre.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec3 dark : source_color = vec3(0.10, 0.02, 0.24);
uniform vec3 bright : source_color = vec3(0.72, 0.42, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x) / TAU;
	float swirl = angle + 0.55 * log(r + 0.05);
	float a = texture(noise_map, vec2(swirl * 1.0 + TIME * 0.05, r * 0.35 - TIME * 0.12)).r;
	float b = texture(noise_map, vec2(swirl * 2.0 - TIME * 0.07, r * 0.6 + TIME * 0.05)).g;
	float mist = smoothstep(0.35, 0.95, a + b * 0.55 - 0.15 * r);
	vec3 color = mix(dark, bright, mist);
	color += bright * 1.4 * exp(-r * r * 9.0);              // Le cœur du tourbillon.
	color += bright * 0.9 * smoothstep(0.72, 0.98, r);      // Le bord incandescent.
	ALBEDO = color;
	ALPHA = 1.0 - smoothstep(0.96, 1.0, r);
}
