extends SubViewport

const FIELD_SCENE := preload("res://scenes/game.tscn")

# Когда исчезает последний материал, рендерер может выгрузить его шейдер.
# Оставляем по одному образцу с поля, без узлов, камеры и буфера кадра.
static var materials: Array[Material] = []


func _ready() -> void:
	size = Vector2i(64, 64)
	own_world_3d = true
	render_target_update_mode = UPDATE_ONCE
	gui_disable_input = true
	var field := FIELD_SCENE.instantiate() as Game
	field.configure_antialiasing(get_tree().root)
	msaa_3d = get_tree().root.msaa_3d
	build_sample(field)
	# В дерево попадает только графика. Не запускаем Game._ready и не расходуем попытку.
	for part in field.find_children("*", "GeometryInstance3D", true, false):
		if part.material_override and not materials.has(part.material_override):
			materials.append(part.material_override)
	for part in field.get_children():
		part.owner = null
		part.reparent(self, false)
	field.free()
	if DisplayServer.get_name() == "headless":
		queue_free()
	else:
		RenderingServer.frame_post_draw.connect(queue_free, CONNECT_ONE_SHOT)


# Важно отрисовать именно игровые материалы, включая группы блоков и цифры над пандой.
func build_sample(field: Game) -> void:
	var sample := Level.new()
	sample.fill_map(["R"])
	field.grid.build_level(sample, 2.0)
	field.conveyor.build(Game.FIELD, sample.size)
	field.slots.resize(Level.SLOTS)
	field.make_slot_visuals()
	field.camera.size = 50.0
	var panda := Shooter.new()
	panda.setup("R", 39)
	panda.position.z = 5.0
	field.add_child(panda)

	# Материал снаряда отличается от материала групп блоков и панд.
	var shot := MeshInstance3D.new()
	shot.mesh = field.bullet_mesh
	shot.material_override = field.color_material(Color.WHITE)
	shot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shot.position = Vector3(4, 2, 0)
	field.add_child(shot)
