extends SceneTree
## Captures du rendu 3D au format d'un téléphone 20:9 (Poco F5 : 2400 x 1080), pour
## comparer deux versions des graphismes :
##   SCREENSHOT_DIR=/tmp/x xvfb-run -a -s "-screen 0 1600x720x24" godot --path . \
##     --fixed-fps 60 --rendering-driver opengl3 --resolution 1600x720 -s res://tools/visual_test.gd
## Le rendu est coupé entre deux captures : c'est bien plus rapide sans carte graphique.

var _out := ""


func _initialize() -> void:
	_out = OS.get_environment("SCREENSHOT_DIR")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	seed(7)
	# RÉGLAGES (facultatif) : par exemple « quality=0,lighting=0,view3d=0 ».
	for setting in OS.get_environment("REGLAGES").split(",", false):
		var sound := root.get_node("Sound")
		var value := int(setting.get_slice("=", 1))
		match setting.get_slice("=", 0):
			"quality": sound.graphics_quality = value
			"lighting": sound.lighting_enabled = value == 1
			"view3d": sound.view_3d_enabled = value == 1
	RenderingServer.render_loop_enabled = false
	if OS.get_environment("SHOTS").contains("menu") or OS.get_environment("SHOTS") == "":
		change_scene_to_file("res://scenes/menu.tscn")
		await _frames(60)
		await _shot("menu")
		current_scene.get("_settings_overlay").visible = true
		await _shot("menu_reglages")
	Levels.current_id = 1
	SaveGame.load_requested = false
	change_scene_to_file("res://scenes/main.tscn")
	await _frames(30)
	var game := current_scene
	var map: Node = game.get_node("World/DungeonMap")
	var heart: Vector2i = map.heart_cell
	var view: Node = game.get("_view3d")
	await _shot("depart")
	# Des salles finies autour d'un couloir, à gauche du cœur : [décalage, taille, salle].
	var plans := [[Vector2i(-7, -5), Vector2i(2, 3), 4], [Vector2i(-10, -4), Vector2i(2, 3), 8],
			[Vector2i(-7, 2), Vector2i(2, 4), 6], [Vector2i(-10, 2), Vector2i(1, 2), 1],
			[Vector2i(-10, 5), Vector2i(2, 2), 5]]
	for x in range(-11, -1):
		for y in range(-1, 2):
			_dig(map, heart + Vector2i(x, y))
	for plan: Array in plans:
		for dy in plan[1].y:
			for dx in plan[1].x:
				_dig(map, heart + plan[0] + Vector2i(dx, dy))
		if map.can_build_block(heart + plan[0], plan[1]):
			map.finish_block_now(map.start_room_block(heart + plan[0], plan[1], plan[2]))
	map.add_gold_to_treasury(600)
	game._add_hero(2, heart + Vector2i(-4, 0))
	game._add_hero(12, heart + Vector2i(-5, 1))
	var orc: Node = game._add_creature(1, heart + Vector2i(-3, 0))
	game._add_creature(4, heart + Vector2i(-3, 1))
	game._add_creature(11, heart + Vector2i(-4, -1))
	for x in range(3, 6):
		map.set_mark(heart + Vector2i(x, 0), true)
	map._redraw_all()
	await _frames(45)
	if view == null: # Vue 2D : une seule image, le reste ne concerne que la 3D.
		await _shot("donjon_hud")
		quit()
		return
	view.center_on(map.cell_to_world(heart + Vector2i(-5, 0)))
	view.set_zoom(1.0)
	game.get_node("HUD").select_unit(orc)
	await _shot("donjon_hud")
	game.get_node("HUD")._show_tab("Salles")
	await _shot("salles_hud")
	game.get_node("HUD").show_pause_menu()
	await _shot("pause")
	game.get_node("HUD").hide_pause_menu()
	game.get_node("HUD").visible = false
	await _shot("donjon")
	view.set_zoom(2.6)
	view.center_on(orc.position)
	await _shot("combat")
	view.set_zoom(1.7)
	view.center_on(map.cell_to_world(heart))
	await _shot("coeur")
	view.center_on(map.cell_to_world(map.portal_cell))
	await _shot("portail")
	quit()


func _dig(map: Node, cell: Vector2i) -> void:
	for i in 40:
		if not map.is_diggable(cell):
			break
		map.dig(cell)
	if map.get_tile(cell) == 3: # DungeonMap.Tile.FLOOR
		map.claimed[cell] = true


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(shot_name: String) -> void:
	var wanted := OS.get_environment("SHOTS")
	if wanted != "" and not shot_name in wanted.split(","):
		return
	RenderingServer.render_loop_enabled = true
	await _frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	RenderingServer.render_loop_enabled = false
	print("CAPTURE ", shot_name, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
