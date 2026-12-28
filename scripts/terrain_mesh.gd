class_name TerrainMesh
## LA GÉOMÉTRIE DU TERRAIN 3D : sols, murs de pierre taillée, roche brute.
##
## view_3d.gd demande un maillage par morceau de carte (8 x 8 cases). Tout le terrain
## partage UN matériau (assets/shaders/terrain.gdshader) dont les images sont rangées en
## couches (Layer) : un morceau = un seul ordre de dessin, ce qu'un téléphone adore.
## Les ombres de contact (au pied des murs, dans les coins) sont calculées ici, une fois
## pour toutes, et rangées dans les sommets : elles ne coûtent rien à l'affichage.

## Les matières, dans l'ordre des planches de tools/terrain_textures.py.
enum Layer { EARTH, ROCK, GOLD, GEM, GRAVEL, COBBLE, FLAGSTONE, ASHLAR, COPING, PLANKS }

const HEIGHT := View3D.WALL_HEIGHT
## Les pierres d'un bloc (couronnement, créneaux, plinthe) : la roche, éclaircie et réchauffée.
const BLOCK_TINT := Color(1.35, 1.10, 0.84)
## Le dessus de la roche inexplorée reste dans l'ombre : le donjon ressort.
const WILD_TINT := Color(0.80, 0.78, 0.66)
const STEPS := 3 ## Découpage d'une face de roche brute (3 x 3 : assez pour l'irrégularité).

## Les salles au sol de bois ou de terre ; les autres sont dallées.
const ROOM_LAYERS := {
	Rooms.Type.LAIR: Layer.PLANKS, Rooms.Type.TAVERN: Layer.PLANKS, Rooms.Type.LIBRARY: Layer.PLANKS,
	Rooms.Type.FARM: Layer.EARTH, Rooms.Type.GRAVEYARD: Layer.GRAVEL, Rooms.Type.TRAINING: Layer.GRAVEL,
}

static var _material: ShaderMaterial
static var _lava: ShaderMaterial

var map: DungeonMap
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uv2 := PackedVector2Array()
var _indices := PackedInt32Array()
## Les réponses déjà calculées de is_masonry, le temps d'un maillage.
var _masonry := {}


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://assets/shaders/terrain.gdshader")
		_material.set_shader_parameter("albedo_map", load("res://assets/terrain/terrain_albedo.png"))
		_material.set_shader_parameter("normal_map", load("res://assets/terrain/terrain_normal.png"))
		_material.set_shader_parameter("noise_map", noise())
	return _material


static func lava_material() -> ShaderMaterial:
	if _lava == null:
		_lava = ShaderMaterial.new()
		_lava.shader = load("res://assets/shaders/lava.gdshader")
		_lava.set_shader_parameter("noise_map", noise())
	return _lava


static func noise() -> Texture2D:
	return load("res://assets/terrain/noise.png")


func _init(dungeon_map: DungeonMap) -> void:
	map = dungeon_map


func is_wall(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= DungeonMap.WIDTH or cell.y >= DungeonMap.HEIGHT:
		return true
	var tile := map.tiles[cell.y * DungeonMap.WIDTH + cell.x]
	return tile == DungeonMap.Tile.EARTH or tile == DungeonMap.Tile.GOLD or tile == DungeonMap.Tile.ROCK \
			or tile == DungeonMap.Tile.GEM


func is_territory(cell: Vector2i) -> bool:
	return map.claimed.has(cell) or map.rooms.has(cell)


## Un mur qui borde ton territoire, même en diagonale (les angles se rejoignent) :
## il devient de la pierre taillée. Les filons gardent leur aspect, pour qu'on les repère.
func is_masonry(cell: Vector2i) -> bool:
	var known: Variant = _masonry.get(cell)
	if known == null:
		known = _find_masonry(cell)
		_masonry[cell] = known
	return known


func _find_masonry(cell: Vector2i) -> bool:
	if not is_wall(cell) or not map.is_inside(cell):
		return false
	var tile := map.get_tile(cell)
	if tile == DungeonMap.Tile.GOLD or tile == DungeonMap.Tile.GEM:
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if is_territory(cell + Vector2i(dx, dy)):
				return true
	return false


## Le maillage des cases x0..x1, y0..y1 (bornes de fin exclues).
func build(x0: int, y0: int, x1: int, y1: int) -> ArrayMesh:
	_masonry.clear()
	var mesh := ArrayMesh.new()
	var lava: Array[Vector2i] = []
	for y in range(y0, y1):
		for x in range(x0, x1):
			var cell := Vector2i(x, y)
			if is_wall(cell):
				_add_wall(cell)
			elif map.is_lava(cell):
				lava.append(cell)
			else:
				_add_floor(cell)
	_commit(mesh, material())
	for cell in lava:
		_flat(cell, -0.02, 0, Color.WHITE)
	_commit(mesh, lava_material())
	return mesh


func _commit(mesh: ArrayMesh, surface_material: Material) -> void:
	if _indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, surface_material)
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_colors = PackedColorArray()
	_uv2 = PackedVector2Array()
	_indices = PackedInt32Array()


func _vertex(at: Vector3, normal: Vector3, tint: Color, light: float, layer: int, rough := 0.0) -> void:
	_vertices.append(at)
	_normals.append(normal)
	# Une couleur de sommet s'arrête à 1 : on range la moitié, le shader la double.
	_colors.append(Color(tint.r * 0.5, tint.g * 0.5, tint.b * 0.5, light))
	_uv2.append(Vector2(layer, rough))


## Une grille de (columns + 1) x (rows + 1) sommets déjà ajoutés -> ses triangles.
func _grid(first: int, columns: int, rows: int) -> void:
	for j in rows:
		for i in columns:
			var a := first + j * (columns + 1) + i
			var b := a + 1
			var c := a + columns + 2
			var d := a + columns + 1
			_indices.append_array([a, b, c, a, c, d])


# ---------------------------------------------------------------------------
# Les murs
# ---------------------------------------------------------------------------

func _wall_look(cell: Vector2i) -> Array:
	var tile := map.get_tile(cell) if map.is_inside(cell) else DungeonMap.Tile.ROCK
	var layer := Layer.ROCK
	if tile == DungeonMap.Tile.EARTH:
		layer = Layer.EARTH
	elif tile == DungeonMap.Tile.GOLD:
		layer = Layer.GOLD
	elif tile == DungeonMap.Tile.GEM:
		layer = Layer.GEM
	var tint := Color.WHITE
	if map.damage.has(cell) and DungeonMap.DIG_HITS.has(tile): # Entamée par les pioches.
		tint = tint.darkened(0.5 * float(map.damage[cell]) / DungeonMap.DIG_HITS[tile])
	return [layer, tint]


## L'irrégularité des (STEPS + 1)² sommets du bord d'une case : nulle là où elle touche une
## case maçonnée (sinon on verrait le jour entre la roche et le mur).
func _roughness(cell: Vector2i) -> PackedFloat32Array:
	var rough := PackedFloat32Array()
	rough.resize((STEPS + 1) * (STEPS + 1))
	rough.fill(1.0)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if (dx == 0 and dy == 0) or not is_masonry(cell + Vector2i(dx, dy)):
				continue
			for j in (range(STEPS + 1) if dy == 0 else [0 if dy < 0 else STEPS]):
				for i in (range(STEPS + 1) if dx == 0 else [0 if dx < 0 else STEPS]):
					rough[j * (STEPS + 1) + i] = 0.0
	return rough


func _add_wall(cell: Vector2i) -> void:
	var look := _wall_look(cell)
	var layer: int = look[0]
	var tint: Color = look[1]
	var masonry := is_masonry(cell)
	var origin := Vector3(cell.x, 0.0, cell.y)
	var rough := PackedFloat32Array() if masonry else _roughness(cell)
	if masonry:
		_masonry_top(cell, tint)
	else:
		var top := tint if layer == Layer.GOLD or layer == Layer.GEM else tint * WILD_TINT
		var first := _vertices.size()
		for j in STEPS + 1:
			for i in STEPS + 1:
				_vertex(origin + Vector3(float(i) / STEPS, HEIGHT, float(j) / STEPS), Vector3.UP, top, 1.0,
						layer, rough[j * (STEPS + 1) + i])
		_grid(first, STEPS, STEPS)
	for direction in DungeonMap.DIRECTIONS:
		var neighbour: Vector2i = cell + direction
		if is_wall(neighbour):
			continue # Face cachée par le bloc voisin : inutile de la dessiner.
		if masonry:
			_masonry_side(cell, direction, tint)
		else:
			_rough_side(cell, direction, layer, tint, rough)


## Une face de roche brute : irrégulière, plus sombre au pied et dans les coins.
func _rough_side(cell: Vector2i, direction: Vector2i, layer: int, tint: Color, rough: PackedFloat32Array) -> void:
	var normal := Vector3(direction.x, 0, direction.y)
	var right := Vector3.UP.cross(normal)
	var center := Vector3(cell.x + 0.5, 0.0, cell.y + 0.5) + normal * 0.5
	var first := _vertices.size()
	for j in STEPS + 1:
		var h := HEIGHT * (1.0 - float(j) / STEPS)
		for i in STEPS + 1:
			var u := float(i) / STEPS - 0.5
			var at := center + right * u + Vector3.UP * h
			# Le même calcul que pour le dessus : les deux faces se rejoignent.
			var corner := Vector3(at.x - cell.x, 0, at.z - cell.y) * STEPS
			_vertex(at, normal, tint, _side_light(cell, direction, right, u, h), layer,
					rough[roundi(corner.z) * (STEPS + 1) + roundi(corner.x)])
	_grid(first, STEPS, STEPS)


## L'ombre de contact sur une face : au pied du mur et dans les angles rentrants.
func _side_light(cell: Vector2i, direction: Vector2i, right: Vector3, u: float, h: float) -> float:
	var light := 0.38 + 0.62 * clampf(h / 0.6, 0.0, 1.0)
	var side := Vector2i(roundi(right.x), roundi(right.z)) * (1 if u > 0.0 else -1)
	if absf(u) > 0.3 and is_wall(cell + direction + side):
		light *= 0.55
	return light


## Le dessus d'un mur maçonné : une assise plate, bordée de pierres de couronnement.
func _masonry_top(cell: Vector2i, tint: Color) -> void:
	_flat(cell, HEIGHT, Layer.COPING, tint * Color(0.92, 0.74, 0.60))
	for direction in DungeonMap.DIRECTIONS:
		if is_wall(cell + direction):
			continue
		var normal := Vector3(direction.x, 0, direction.y)
		var right := Vector3.UP.cross(normal)
		var center := Vector3(cell.x + 0.5, HEIGHT + 0.05, cell.y + 0.5) + normal * 0.41
		_box(center, right, normal, Vector3(1.0, 0.13, 0.30), Layer.ROCK, tint * BLOCK_TINT)
		# Un merlon par case : la silhouette d'un rempart, sans cacher la salle.
		_box(center + Vector3.UP * 0.15, right, normal, Vector3(0.42, 0.18, 0.24), Layer.ROCK, tint * BLOCK_TINT * 1.25)


## Une face de pierre taillée, avec sa plinthe.
func _masonry_side(cell: Vector2i, direction: Vector2i, tint: Color) -> void:
	var normal := Vector3(direction.x, 0, direction.y)
	var right := Vector3.UP.cross(normal)
	var center := Vector3(cell.x + 0.5, 0.0, cell.y + 0.5) + normal * 0.5
	var layer := Layer.ASHLAR if is_territory(cell + direction) else Layer.ROCK
	var first := _vertices.size()
	for h: float in [HEIGHT, 0.6, 0.0]:
		for u: float in [-0.5, -0.2, 0.2, 0.5]:
			_vertex(center + right * u + Vector3.UP * h, normal, tint, _side_light(cell, direction, right, u, h), layer)
	_grid(first, 3, 2)
	_box(center + normal * 0.03 + Vector3.UP * 0.08, right, normal, Vector3(1.0, 0.16, 0.07), Layer.ROCK, tint * BLOCK_TINT, 0.6)


## Une boîte (sans dessous) : « size » = largeur (le long de « right »), hauteur, épaisseur.
func _box(center: Vector3, right: Vector3, normal: Vector3, size: Vector3, layer: int, tint: Color, light := 1.0) -> void:
	var r := right * size.x * 0.5
	var u := Vector3.UP * size.y * 0.5
	var n := normal * size.z * 0.5
	for face: Array in [[n, r], [-n, -r], [r, -n], [-r, n]]:
		var out: Vector3 = center + face[0]
		var side: Vector3 = face[1]
		var facing: Vector3 = (face[0] as Vector3).normalized()
		var first := _vertices.size()
		_vertex(out - side + u, facing, tint, light, layer)
		_vertex(out + side + u, facing, tint, light, layer)
		_vertex(out - side - u, facing, tint, light * 0.7, layer)
		_vertex(out + side - u, facing, tint, light * 0.7, layer)
		_grid(first, 1, 1)
	var top := _vertices.size()
	_vertex(center + u - r - n, Vector3.UP, tint, light, layer)
	_vertex(center + u + r - n, Vector3.UP, tint, light, layer)
	_vertex(center + u - r + n, Vector3.UP, tint, light, layer)
	_vertex(center + u + r + n, Vector3.UP, tint, light, layer)
	_grid(top, 1, 1)


# ---------------------------------------------------------------------------
# Les sols
# ---------------------------------------------------------------------------

func _flat(cell: Vector2i, height: float, layer: int, tint: Color) -> void:
	var first := _vertices.size()
	for j in 2:
		for i in 2:
			_vertex(Vector3(cell.x + i, height, cell.y + j), Vector3.UP, tint, 1.0, layer)
	_grid(first, 1, 1)


## Le sol d'une case : quatre rangées de sommets, plus sombres contre les murs. Il
## déborde un peu sous la roche brute, dont le pied est irrégulier.
func _add_floor(cell: Vector2i) -> void:
	var layer := Layer.GRAVEL
	var tint := Color.WHITE
	if map.rooms.has(cell):
		var room := map.get_room(cell)
		layer = ROOM_LAYERS.get(room, Layer.FLAGSTONE)
		tint = Color.WHITE.lerp(Rooms.INFO[room]["color"].lightened(0.5), 0.35)
	elif map.rival_claimed.has(cell):
		layer = Layer.COBBLE
		tint = Color(0.6, 0.72, 1.1)
	elif map.claimed.has(cell):
		layer = Layer.COBBLE
		tint = Color(0.72, 0.64, 0.60)
	var walls := {}
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			walls[Vector2i(dx, dy)] = is_wall(cell + Vector2i(dx, dy))
	var first := _vertices.size()
	const STOPS := [0.0, 0.3, 0.7, 1.0]
	for j in 4:
		for i in 4:
			var light := 1.0
			var dx := -1 if i == 0 else (1 if i == 3 else 0)
			var dy := -1 if j == 0 else (1 if j == 3 else 0)
			var x: float = STOPS[i]
			var z: float = STOPS[j]
			var wall_x: bool = dx != 0 and walls[Vector2i(dx, 0)]
			var wall_y: bool = dy != 0 and walls[Vector2i(0, dy)]
			if wall_x:
				x += 0.16 * dx
			if wall_y:
				z += 0.16 * dy
			if wall_x or wall_y:
				light = 0.12 if wall_x and wall_y else 0.28
			elif dx != 0 and dy != 0 and walls[Vector2i(dx, dy)]:
				light = 0.4
			_vertex(Vector3(cell.x + x, 0.0, cell.y + z), Vector3.UP, tint, light, layer)
	_grid(first, 3, 3)
