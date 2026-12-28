shader_type spatial;
// Une flamme vivante, toujours tournée vers la caméra (l'axe vertical reste droit).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec3 outer : source_color = vec3(1.0, 0.38, 0.06);
varying flat float seed;

void vertex() {
	seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.73, 0.41)));
	vec3 origin = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec3 up = normalize(mix(VIEW_MATRIX[1].xyz, vec3(0.0, 1.0, 0.0), 0.35));
	float size = length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * vec4(origin + vec3(VERTEX.x * size, 0.0, 0.0) + up * VERTEX.y * size, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y); // p.y : 0 au pied, 1 à la pointe.
	float t = TIME * 1.1 + seed * 13.0;
	float n = texture(noise_map, vec2(p.x * 0.16 + seed, p.y * 0.30 - t * 0.55)).r - 0.5;
	float m = texture(noise_map, vec2(p.x * 0.35 - seed, p.y * 0.55 - t * 0.95)).g - 0.5;
	p.x += (n * 1.3 + m * 0.7) * p.y;
	float width = 0.62 * sqrt(max(p.y + 0.02, 0.0)) * pow(max(1.0 - p.y, 0.0), 0.75) * 1.9;
	float body = 1.0 - smoothstep(0.0, 1.0, abs(p.x) / max(width, 0.001));
	float heat = clamp(body * (1.25 - 0.55 * p.y) + m * 0.35 * p.y, 0.0, 1.0) * smoothstep(0.0, 0.08, p.y);
	vec3 inner = mix(outer, vec3(1.0, 0.92, 0.62), 0.75);
	ALBEDO = mix(outer * 1.1, inner * 1.5, smoothstep(0.35, 0.85, heat)) * smoothstep(0.05, 0.45, heat);
}
