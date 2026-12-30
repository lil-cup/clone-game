extends SceneTree

const Simulation = preload("res://tools/queue_simulation.gd")
const Maps = preload("res://scripts/campaign_maps.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	# Одна пустая клетка открывает сразу две линии. Обе маски должны исчезнуть.
	var cross := Level.new()
	cross.fill_map(["..R..", ".RBR.", "RBR..", ".R...", "....."])
	assert(cross.add_hidden(Vector2i(1, 2)) and cross.add_hidden(Vector2i(2, 1)))
	assert(cross.hit(Vector2i(2, 2), "R") == Level.Hit.BLOCK)
	assert(cross.revealed.size() == 2 and cross.hidden_blocks.is_empty())
	var rows := []
	for y in 12:
		rows.append("............")
	rows[4] = "...R........"
	rows[5] = "...RRRR....."
	rows[6] = ".....RBR...."
	rows[7] = "......R....."
	var start := Vector2i(3, 4)
	var secret := Vector2i(6, 6)
	var path := [start, Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5), Vector2i(5, 6)]
	var data := {"name":"Змея", "map":rows, "columns":3, "hidden_blocks":[secret], "snake":path}
	var packs := Maps.new(func(_n): return {70:data})
	var board: Level = packs.open(70)
	assert(board != null and board.blocks_left() == 9)
	for invalid in [[], [start], [start, start], [start, secret], [start, path[2]], [start, path[1], start], [1, 2]]:
		data.snake = invalid
		assert(packs.open(70) == null)
	data.snake = path
	for invalid in [[start], [secret, secret], [Vector2i.ZERO], ["B"], 1]:
		data.hidden_blocks = invalid
		assert(packs.open(70) == null)
	assert(not board.add_cover(secret) and not board.add_generator(start, 1))
	assert(not board.add_key(path[1], "Y"))
	for cached in [false, true]:
		var copy := board.copy_board()
		if cached:
			copy.cache_lane_fronts()
		assert(copy.hit(secret, "B") == Level.Hit.MISS)
		assert(copy.hit(start, "B") == Level.Hit.MISS)
		assert(copy.hit(start, "R") == Level.Hit.SNAKE)
		assert(copy.first_block(3, 6) == secret and copy.revealed == [secret])
		assert(copy.first_block(3, 4) == start and copy.snake.size() == 4)
		assert(copy.hit(secret, "B") == Level.Hit.BLOCK)
		for i in 4:
			assert(copy.hit(start, "R") == Level.Hit.SNAKE)
		assert(copy.snake.is_empty() and copy.blocks_left() == 3)
	assert(board.snake == path and board.hidden_blocks.has(secret))
	board.cache_lane_fronts()
	var sim := Simulation.new()
	var rng := RandomNumberGenerator.new()
	assert(not sim.visible_counts(board).has("B"))
	var columns: Array[Array] = [[{"color":"R","ammo":7,"hide":false}], [{"color":"B","ammo":1,"hide":false}], []]
	assert(not sim.play(board, columns, Simulation.RANDOM, rng))
	columns[0][0].ammo = 8
	for strategy in 4:
		assert(sim.play(board, columns, strategy, rng))
	board.campaign_layouts = [{"columns":columns}]
	Game.level_index = board.index
	Game.prepared_level = board
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	assert(game.grid.masks.has(secret) and game.grid.snakes.size() == 1 and game.grid.snakes[0].path.size() == 5)
	var red: Shooter = game.columns[0][0]
	var blue: Shooter = game.columns[1][0]
	game.send_to_belt(red)
	var opened := false
	for frame in 1600:
		await process_frame
		assert(game.blocks_remaining == board.blocks_left())
		if game.board_cleared:
			break
		if not opened and game.grid.masks.is_empty():
			assert(game.grid.blocks.has(secret))
			opened = true
			game.send_to_belt(blue)
		for panda in [red, blue]:
			if is_instance_valid(panda) and panda.state == Shooter.State.IN_SLOT:
				game.send_to_belt(panda)
	assert(opened and game.board_cleared and board.destroyed == 9)
	# Даём последнему снаряду долететь и гнезду закрыться.
	for frame in 45:
		if not is_instance_valid(game.grid.snakes[0].model):
			break
		await process_frame
	assert(game.grid.blocks.is_empty() and game.grid.snakes[0].path.is_empty())
	assert(not is_instance_valid(game.grid.snakes[0].model))
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for frame in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS snake")
	quit()
