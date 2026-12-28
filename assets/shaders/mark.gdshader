shader_type spatial;
// Une case « à creuser » : un cadre de braise qui respire, avec la pioche au milieu.
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled;
uniform sampler2D icon : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0, 0.62, 0.18);

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float edge = max(p.x, p.y);
	float pulse = 0.7 + 0.3 * sin(TIME * 3.5);
	float corner = smoothstep(0.38, 0.62, min(p.x, p.y));  // Les coins sont plus marqués.
	float frame = smoothstep(0.80, 0.86, edge) * (1.0 - smoothstep(0.93, 0.97, edge));
	float veil = 0.13 * pulse * (1.0 - step(0.95, edge));
	vec4 i = texture(icon, (UV - 0.5) / 0.62 + 0.5);
	float inside = step(max(p.x, p.y), 0.60);
	ALBEDO = mix(tint * 1.25, i.rgb * 1.15, i.a * inside);
	ALPHA = max(max(frame * (0.35 + 0.65 * corner) * pulse, veil), i.a * inside * 0.95);
}
