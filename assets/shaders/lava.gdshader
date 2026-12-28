shader_type spatial;
// La lave : une croûte sombre qui dérive sur un fond incandescent.
render_mode unshaded, cull_disabled;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 bend = texture(noise_map, at * 0.11 + TIME * 0.006).rg - 0.5;
	float a = texture(noise_map, at * 0.19 + bend * 0.7 + vec2(TIME * 0.011, 0.0)).r;
	float b = texture(noise_map, at * 0.33 - bend * 0.5 - vec2(0.0, TIME * 0.015)).g;
	float heat = 1.0 - smoothstep(0.0, 0.42, abs(a - b));
	vec3 crust = vec3(0.24, 0.03, 0.01);
	vec3 hot = mix(vec3(0.95, 0.13, 0.01), vec3(1.7, 0.85, 0.18), heat * heat);
	ALBEDO = mix(crust, hot, smoothstep(0.02, 0.55, heat));
}
