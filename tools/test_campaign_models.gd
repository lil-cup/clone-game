extends SceneTree
# Только загрузка и геометрия. Подбор очередей здесь не выполняется.
const Maps := preload("res://scripts/campaign_maps.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var maps := Maps.new()
	var walls := 0
	var eggs := 0
	var snakes := 0
	for n in range(1, 201):
		var board := maps.open_playable(n)
		assert(board != null, str(n))
		if board.walls.is_empty() and board.egg_counts.is_empty() and board.snake.is_empty():
			continue
		var grid := Board.new()
		root.add_child(grid)
		grid.build_level(board, Game.FIELD)
		if not board.walls.is_empty():
			walls += 1
			var width := 0.0
			for layer in grid.get_children():
				if layer.name.begins_with("WallWood"):
					assert(layer.multimesh.mesh.surface_get_material(0).albedo_texture != null)
			assert(grid.find_children("WallWood*", "MultiMeshInstance3D", false, false).size() > 0)
			for group in grid.wall_section_poses():
				for pose: Transform3D in group:
					var span := pose.basis.get_scale() * 2.0
					var end := pose.origin
					var horizontal := end.z < 0 or end.z > board.size
					width += span.x if horizontal else span.z
					var depth := span.z if horizontal else span.x
					assert(depth * grid.scale.x < grid.rail_gap - Conveyor.RAIL_WIDTH * 0.5)
			assert(is_equal_approx(width, board.walls.size()))
		if not board.egg_counts.is_empty():
			eggs += 1
			var box: Rect2i = board.egg_counts.keys()[0]
			var tray := grid.trays[box]
			assert(tray.has_node("Tray6") and tray.shells.size() == 6)
			for cell in grid.pockets.keys():
				assert(not grid.blocks.has(cell))
				assert(tray.shells[cell].global_position.is_equal_approx(grid.to_global(grid.cell_center(cell) - Vector3.UP * 0.5)))
				grid.remove_cover(cell)
				assert(tray.scars[cell] == 6)
				grid.remove_block(cell)
			assert(grid.trays.is_empty() and grid.pockets.is_empty())
		if not board.snake.is_empty():
			snakes += 1
			assert(grid.snakes.size() == 1 + int(not board.second_snake.is_empty()))
			if n == 108:
				assert(grid.snakes.size() == 2)
				var first := grid.snakes[0].model
				var second := grid.snakes[1].model
				assert(first.skin.material_override.albedo_color != second.skin.material_override.albedo_color)
				var green := board.snake[0]
				var blue := board.second_snake[0]
				var untouched := second.length_now
				var count := board.second_snake.size()
				assert(board.get_cell(green.x, green.y) == "G" and board.get_cell(blue.x, blue.y) == "B")
				assert(board.hit(green, "B") == Level.Hit.MISS)
				assert(board.hit(blue, "G") == Level.Hit.MISS)
				assert(board.hit(green, "G") == Level.Hit.SNAKE)
				grid.retreat_snake(green)
				first.motion.custom_step(0.12)
				assert(board.second_snake.size() == count and grid.snakes[1].path.size() == count)
				assert(second.length_now == untouched)
				untouched = first.length_now
				assert(board.hit(blue, "B") == Level.Hit.SNAKE)
				grid.retreat_snake(blue)
				second.motion.custom_step(0.12)
				assert(first.length_now == untouched and grid.snakes[0].path.size() == board.snake.size())
				print("PASS independent green and blue snakes")
			for view in grid.snakes:
				var count := view.path.size()
				var model := view.model
				var previous := model.length_now
				for i in count:
					grid.retreat_snake(view.path[0])
					model.motion.custom_step(0.16)
					assert(model.length_now < previous)
					previous = model.length_now
				assert(view.path.is_empty() and previous < 0)
		grid.queue_free()
		await process_frame
	assert(walls == 16 and eggs == 11 and snakes == 10)
	print("PASS campaign models ", walls, " walls, ", eggs, " trays, ", snakes, " snake levels")
	quit()
