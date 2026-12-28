shader_type spatial;
// Un cristal taillé : sombre de face, incandescent sur ses arêtes et en son cœur.
render_mode specular_schlick_ggx;
uniform vec3 deep : source_color = vec3(0.6, 0.02, 0.04);
uniform vec3 glow : source_color = vec3(1.0, 0.25, 0.2);

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = pow(1.0 - facing, 2.0);
	float beat = 0.75 + 0.25 * sin(TIME * 6.0);
	ALBEDO = deep * 0.6;
	ROUGHNESS = 0.12;
	SPECULAR = 0.9;
	EMISSION = deep * (0.25 + 0.45 * pow(facing, 3.0) * beat) + glow * edge * 0.9;
}
