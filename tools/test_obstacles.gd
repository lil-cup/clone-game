extends SceneTree

const Simulation = preload("res://tools/queue_simulation.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var board := Level.new()
	board.fill_map(["R"])
	board.cache_lane_fronts()
	assert(not board.add_cover(Vector2i(-1, 0)))
	assert(board.add_cover(Vector2i.ZERO))
	assert(not board.add_cover(Vector2i.ZERO))
	var copy := board.copy_board()
	assert(copy.hit(Vector2i.ZERO, "Y") == Level.Hit.MISS)
	assert(copy.hit(Vector2i.ZERO, "R") == Level.Hit.COVER)
	assert(copy.blocks_left() == 1 and copy.first_block(0, 0) == Vector2i.ZERO)
	assert(copy.hit(Vector2i.ZERO, "R") == Level.Hit.BLOCK)
	assert(copy.first_block(0, 0).x < 0)
	assert(board.covers.size() == 1 and board.blocks_left() == 1)
	# Прогноз может убрать клетку раньше прилёта снарядов.
	var armored := Level.new()
	armored.fill_map(["R"])
	assert(armored.add_cover(Vector2i.ZERO, 2))
	var view := Board.new()
	view.build_level(armored, 1.0)
	var armor := view.cover_mesh
	# В headless у Godot нет графического буфера MultiMesh.
	var rendered := DisplayServer.get_name() != "headless"
	assert(not rendered or armor.get_instance_color(1).to_html(false) == Level.COLORS.Y.to_html(false))
	for i in 3:
		armored.hit(Vector2i.ZERO, "R")
	view.remove_cover(Vector2i.ZERO)
	assert(view.cover_cells[Vector2i.ZERO].size() == 1)
	assert(not rendered or armor.get_instance_color(1).to_html(false) == Level.COLORS.W.to_html(false))
	assert(not rendered or armor.get_instance_color(3).to_html(false) == Level.COLORS.R.to_html(false))
	view.remove_cover(Vector2i.ZERO)
	assert(view.cover_cells.is_empty())
	for i in 4:
		assert(not rendered or armor.get_instance_transform(i).basis.x.is_zero_approx())
	view.free()
	var sim := Simulation.new()
	var columns: Array[Array] = [[{"color":"R","ammo":1,"hide":false}]]
	var rng := RandomNumberGenerator.new()
	assert(not sim.play(board, columns, Simulation.RANDOM, rng))
	var pair := [{"color":"R","ammo":1},{"color":"R","ammo":1}]
	copy = board.copy_board()
	sim.fire_group(copy, pair)
	assert(copy.blocks_left() == 0 and sim.total_ammo(pair) == 0)
	columns[0][0].ammo = 2
	assert(sim.play(board, columns, Simulation.RANDOM, rng))
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	var rows := []
	for y in 12:
		rows.append("......R....." if y == 6 else "............")
	board.fill_map(rows)
	assert(board.covers.is_empty() and not board.add_cover(Vector2i.ZERO))
	assert(board.add_cover(Vector2i(6, 6)))
	board.cache_lane_fronts()
	board.index = 32
	board.column_count = 3
	board.campaign_layouts = [{"columns":[columns[0], [], []]}]
	Game.level_index = board.index
	Game.prepared_level = board
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	var panda: Shooter = game.columns[0][0]
	assert(game.grid.cover_cells.size() == 1)
	game.send_to_belt(panda)
	var exposed := false
	for frame in 600:
		await process_frame
		if game.board_cleared:
			break
		if game.grid.cover_cells.is_empty():
			assert(game.blocks_remaining == 1 and game.grid.blocks.size() == 1)
			exposed = true
	assert(exposed and game.board_cleared)
	for frame in 20:
		await process_frame
	assert(game.grid.blocks.is_empty())
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for frame in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS obstacles")
	quit()
