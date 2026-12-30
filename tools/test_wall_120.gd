extends SceneTree

const Maps = preload("res://scripts/campaign_maps.gd")


func _initialize() -> void:
	run.call_deferred()


func check_walls(game: Game) -> void:
	var board := game.level
	assert(board.wall_section == 2 and board.walls.size() == 48)
	assert(board.blocks_left() == 685)
	var count := 0
	var expected := game.grid.wall_section_poses()
	var used := {}
	for group in expected:
		assert(group.size() == 6)
		for transform: Transform3D in group:
			assert(transform.basis.is_equal_approx(Basis.IDENTITY))
			var pos := transform.origin
			var key := Vector3i(pos.round())
			assert(pos.distance_to(Vector3(key)) < 0.0001)
			assert(key.x in [-1, 33] and key.z in range(5, 28, 2) and key.y == 0)
			assert(not used.has(key))
			used[key] = true
	assert(used.size() == 24)
	for layer in game.grid.get_children():
		if not layer.name.begins_with("WallWood"):
			continue
		var batch: MultiMesh = layer.multimesh
		count += batch.instance_count
		var group: Array = expected[int(layer.name.trim_prefix("WallWood")) - 1]
		assert(batch.instance_count == group.size())
		var size := batch.mesh.get_aabb().size
		assert(size.x > 1.95 and size.x <= 2 and size.z > 1.95 and size.z <= 2)
		assert(batch.mesh.surface_get_material(0).albedo_texture != null)
		# В headless-драйвере чтение трансформаций MultiMesh может возвращать нули.
		for i in batch.instance_count:
			var pose := batch.get_instance_transform(i)
			if pose.origin == Vector3.ZERO:
				continue
			assert(pose.is_equal_approx(group[i]))
	assert(count == 24)
	var gap := game.conveyor.gap - Conveyor.RAIL_WIDTH * 0.5
	assert(2.0 * game.grid.scale.x < gap)
	var copy := board.copy_board()
	assert(copy.wall_section == 2 and copy.walls == board.walls)
	copy.walls.clear()
	copy.cache_lane_fronts()
	for side in 4:
		for lane in board.size:
			if side in [1, 3] and lane >= 4 and lane < 28:
				assert(board.first_block(side, lane) == Vector2i(-1, -1))
			else:
				assert(board.first_block(side, lane) == copy.first_block(side, lane))


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var maps := Maps.new()
	var walls := 0
	for n in range(1, 201):
		var board := maps.open_playable(n)
		assert(board != null, str(n))
		# После замены уровней 121–140 крупные секции применяются ещё на трёх картах.
		assert(board.wall_section == (2 if n in [120, 124, 127, 138] else 0), str(n))
		if not board.walls.is_empty():
			walls += 1
	assert(walls == 14)
	for slot in 4:
		Progress.test_config = ConfigFile.new()
		Progress.write("campaign_layout_119", slot)
		for kind in BoosterBar.KINDS:
			Progress.take_booster_gift(kind.id)
		Game.level_index = 119
		change_scene_to_file("res://scenes/game.tscn")
		await scene_changed
		var game := current_scene as Game
		var lesson := game.tutorial
		for dims in [Vector2i(320, 568), Vector2i(390, 844), Vector2i(1280, 720)]:
			root.size = dims
			for i in 6:
				await process_frame
			assert(paused and lesson.step == Tutorial.Step.INTRO and lesson.intro_key == "guide_walls")
			assert(lesson.focus.has_area() and not lesson.focus.intersects(lesson.bubble.get_rect()))
		check_walls(game)
		lesson.advance()
		assert(paused and lesson.step == Tutorial.Step.PRACTICE)
		lesson.hit_area.pressed.emit()
		assert(not paused and game.on_belt_count() == 1)
		for i in 480:
			if game.level.destroyed > 0:
				break
			await process_frame
		assert(game.level.destroyed > 0 and game.level.walls.size() == 48)
		print("PASS walls lesson ", slot + 1)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()
