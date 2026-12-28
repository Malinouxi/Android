shader_type canvas_item;
// Assombrit doucement les bords de l'écran, sous l'interface.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	COLOR = vec4(0.015, 0.008, 0.02, 0.62 * smoothstep(0.55, 1.65, length(p * vec2(0.95, 0.9))));
}
