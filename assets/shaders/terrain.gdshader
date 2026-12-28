shader_type spatial;
// LE TERRAIN : tous les sols et tous les murs, en un seul matériau.
// Les images (voir tools/terrain_textures.py) sont posées selon la position dans le
// monde : pas de couture entre deux cases. Ce que donne chaque sommet (terrain_mesh.gd) :
//   COLOR.rgb teinte (moitié) ; COLOR.a ombre de contact (1 = en pleine lumière, 0 = dans un coin)
//   UV2.x numéro de la matière ; UV2.y relief (0 = maçonnerie droite, 1 = roche brute)
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform sampler2DArray albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float normal_strength = 1.0;

varying flat float layer;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	layer = UV2.x;
	// La roche brute est irrégulière : un bruit doux déplace ses sommets.
	vec3 n = textureLod(noise_map, world.xz * 0.083 + world.y * 0.05, 0.0).rgb - 0.5;
	VERTEX += vec3(n.x * 0.30, n.y * 0.42 * step(0.3, world.y), n.z * 0.30) * UV2.y;
	// L'image suit la face : à plat, ou debout le long du mur.
	if (abs(NORMAL.y) > 0.5) {
		UV = world.xz * 0.5;
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = vec3(0.0, 0.0, 1.0);
	} else {
		vec3 right = cross(vec3(0.0, 1.0, 0.0), NORMAL);
		UV = vec2(dot(world, right), -world.y) * 0.5;
		TANGENT = right;
		BINORMAL = vec3(0.0, -1.0, 0.0);
	}
}

void fragment() {
	vec3 tint = COLOR.rgb * 2.0;
	vec4 a = texture(albedo_map, vec3(UV, layer));
	vec4 b = texture(normal_map, vec3(UV, layer));
	// De grandes taches douces cassent la répétition des images.
	float patches = texture(noise_map, UV * 0.17).g;
	float contact = COLOR.a * COLOR.a * (3.0 - 2.0 * COLOR.a);
	ALBEDO = a.rgb * tint * (0.62 + 0.76 * patches) * mix(0.30, 1.0, contact);
	vec2 bump = (b.rg * 2.0 - 1.0) * normal_strength;
	// b.a : l'or et les cristaux des filons. Ils brillent un peu d'eux-mêmes.
	NORMAL = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL * sqrt(max(0.05, 1.0 - dot(bump, bump))));
	ROUGHNESS = a.a;
	SPECULAR = 0.45 + 0.4 * b.a;
	float twinkle = smoothstep(0.55, 0.8, texture(noise_map, UV * 1.7 + vec2(TIME * 0.02, -TIME * 0.013)).r);
	EMISSION = a.rgb * tint * b.a * (0.10 + 0.9 * twinkle * twinkle);
}
