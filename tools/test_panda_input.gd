extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func tap(pos: Vector2, touch: bool) -> void:
	for down in [true, false]:
		if touch:
			var finger := InputEventScreenTouch.new()
			finger.position = root.get_screen_transform() * pos
			finger.pressed = down
			Input.parse_input_event(finger)
			Input.flush_buffered_events()
		else:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.pressed = down
			mouse.position = pos
			root.push_input(mouse, true)
		await process_frame


# Проверяем реальную модель, включая верх, лапы и цифры, независимо от размеров зоны.
func check_body(game: Game, panda: Shooter, reserve: bool) -> void:
	var bounds := Rect2(game.camera.unproject_position(panda.label.global_position), Vector2.ZERO)
	for vertex in panda.body.mesh.get_faces():
		bounds = bounds.expand(game.camera.unproject_position(panda.body.to_global(vertex)))
	for x in [bounds.position.x, bounds.get_center().x, bounds.end.x]:
		for y in [bounds.position.y, bounds.get_center().y, bounds.end.y]:
			var point := game.screen_to_world(Vector2(x, y))
			assert(game.pick(point) == panda)
			assert(game.pick_in_columns(point) == (null if reserve else panda))
	for side in [-1, 1]:
		var edge := bounds.get_center() + Vector2(side * bounds.size.x * 0.6, 0)
		assert(game.pick(game.screen_to_world(edge)) == panda)


func check_size(size: Vector2i, touch: bool) -> void:
	root.size = size
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Game.level_index = 25
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	for i in 12:
		await process_frame
	# Две соседние панды в запасе, как после завершения круга.
	for i in 2:
		var s: Shooter = game.columns[i].pop_front()
		s.column = -1
		game.finish_lap(s)
	game.layout_columns(false)
	for i in 35:
		await process_frame
	var first: Shooter = game.slots[0]
	var second: Shooter = game.slots[1]
	var front: Shooter = game.columns[1][0]
	check_body(game, first, true)
	check_body(game, second, true)
	check_body(game, front, false)
	assert(game.pick((first.position + second.position) / 2) == null)
	assert(game.pick((front.position + game.columns[0][0].position) / 2) == null)
	var back: Shooter = game.columns[1][1]
	if back.visible:
		var number := game.screen_to_world(game.camera.unproject_position(back.label.global_position))
		assert(game.pick(number) == null and game.pick_in_columns(number) == back)
		assert(not game.panda_area(front).intersects(game.panda_area(back)))
	# От одного касания, включая эмуляцию мыши на телефоне, уезжает ровно одна панда.
	await tap(game.camera.unproject_position(second.label.global_position), touch)
	assert(game.on_belt_count() == 1 and second.slot == -1 and game.slots[0] == first, str([size,touch]))
	await tap(game.camera.unproject_position(front.label.global_position), touch)
	assert(game.on_belt_count() == 2 and front.state != Shooter.State.IN_COLUMN)
	if size == Vector2i(405, 820):
		var other: Shooter = game.columns[2][1]
		var point := game.camera.unproject_position(other.label.global_position)
		assert(other.visible and point.y < game.booster_bar.global_position.y)
		await tap(point, touch)
		assert(game.on_belt_count() == 2 and other.state == Shooter.State.IN_COLUMN)
		game.booster_bar.use("pick")
		await tap(point, touch)
		assert(game.on_belt_count() == 3 and other.state != Shooter.State.IN_COLUMN)
		assert(not game.picking and Progress.boosters("pick") == 2)
	assert(not paused)
	print("PASS нажатие по цифрам, телу и рядом с пандой ", size, " касание ", touch)


func run() -> void:
	assert(Input.is_emulating_mouse_from_touch())
	await check_size(Vector2i(1280, 720), false)
	await check_size(Vector2i(320, 568), true)
	await check_size(Vector2i(405, 820), true)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()
