class_name UnitPortrait
extends SubViewport
## Le PORTRAIT VIVANT d'une créature, dans la fiche de l'interface : son vrai modèle 3D,
## éclairé comme un tableau, dans un petit monde à part. Il ne se dessine que lorsqu'une
## fiche est ouverte : le reste du temps, il ne coûte rien.

var _model: Node3D
var _shown := ""


func _init() -> void:
	size = Vector2i(256, 256)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.48, 0.62)
	environment.ambient_light_energy = 0.55
	var camera := Camera3D.new()
	camera.environment = environment
	camera.fov = 30.0
	camera.position = Vector3(0.0, 0.80, 1.62)
	camera.rotation.x = -0.11
	add_child(camera)
	# La lumière d'une torche devant à gauche, un liseré froid derrière à droite.
	for lamp: Array in [[Vector3(-28, -38, 0), Color(1.0, 0.80, 0.58), 1.25], [Vector3(-20, 150, 0), Color(0.55, 0.62, 1.0), 1.1]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = lamp[0]
		light.light_color = lamp[1]
		light.light_energy = lamp[2]
		add_child(light)


## Montre une créature (null : plus personne, le portrait s'arrête).
func show_unit(unit: Unit) -> void:
	if unit == null:
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	var sprite: String = unit.sprite_info()[0]
	var tint := Color(unit.self_modulate.r, unit.self_modulate.g, unit.self_modulate.b)
	var key := sprite + tint.to_html()
	if key == _shown:
		return
	_shown = key
	if _model != null:
		_model.queue_free()
	_model = VoxelModels.character(sprite, tint)
	_model.rotation.y = 0.2
	add_child(_model)
	var rig: Dictionary = _model.get_meta("rig")
	var player: AnimationPlayer = rig.get("anim")
	if player != null and player.has_animation("idle"):
		player.play("idle")
	if rig["kind"] != "humanoid": # Une bête : plus basse et plus longue, on recule.
		_model.scale = Vector3.ONE * 0.85
		_model.position.y = 0.1
