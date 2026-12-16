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
