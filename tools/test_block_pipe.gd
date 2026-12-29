extends "res://tools/campaign_batch.gd"

# --fixed-fps 60. Флаг -- plan добавляет покадровую проверку трёх темпов.
const PIPE_LEVELS := [102, 107, 111, 118, 126, 130, 146, 156, 162, 167, 173, 180, 186, 192]
const Access = preload("res://tools/block_access.gd")
const PathQueues = preload("res://tools/path_queues.gd")


func pipe_sample() -> Level:
	var board := Level.new()
	var rows := []
	rows.resize(12)
	rows.fill("............")
	rows[2] = "..DDDDDDDD.."
	board.fill_map(rows)
	board.index = 101
	board.column_count = 4
	board.campaign_layouts = [{"columns":[[{"color":"D", "ammo":16, "hide":false}], [], [], []]}]
	assert(not board.add_block_pipe(Vector2i(-1, 0), "D"))
	assert(not board.add_block_pipe(Vector2i.ZERO, "R"))
	assert(board.add_block_pipe(Vector2i(3, 3), "D"))
	assert(not board.add_block_pipe(Vector2i(6, 6), "D"))
	return board


func volley() -> void:
	var board := pipe_sample()
	var game := await start_match(board, 102, 0, 11000)
	var pipe: Game.BlockPipe = game.block_pipe
	var panda: Shooter = game.columns[0][0]
	# Корпус перекрывает нижний луч. Восемь выстрелов сверху
	# резервируют попадания сразу, повторный выстрел ничего не тратит.
	game.shoot(panda, Vector2i(0, 4))
	assert(panda.ammo == 16)
	for x in range(2, 10):
		game.shoot(panda, Vector2i(2, 11 - x))
		game.shoot(panda, Vector2i(2, 11 - x))
	assert(panda.ammo == 8 and game.flying_bullets.size() == 8)
	assert(not game.board_cleared and game.blocks_remaining == 8)
	game.update_shot_effects(Game.BULLET_TIME * 0.9)
	pipe.commit()
	assert(pipe.stock == 8 and pipe.flights.is_empty())
	game.update_shot_effects(Game.BULLET_TIME * 0.2)
	pipe.commit()
	assert(pipe.stock == 7 and pipe.counter.text == "7" and pipe.flights.size() == 1)
	pipe.advance(0.201)
	assert(pipe.stock == 6 and pipe.flights.size() == 2 and game.grid.blocks.is_empty())
	assert(PathQueues.demand(game.level) == {"D":8})
	pipe.advance(1.20)
	assert(pipe.stock == 0 and not pipe.model.visible and not game.level.pipe_area.has_area())
	assert(not pipe.flights.is_empty() and not game.board_cleared)
	assert(game.level.first_block(0, 4) == Vector2i(4, 2))
	pipe.advance(1.0)
	assert(game.grid.blocks.size() == 8 and game.level.pipe_extra == 0)
	game.shoot(panda, Vector2i(0, 4))
	game.update_shot_effects(0.2)
	pipe.commit()
	assert(panda.ammo == 7 and game.level.blocks_left() == 7 and game.grid.blocks.size() == 7)


func closed_pipe() -> void:
	var board := pipe_sample()
	for side in 4:
		assert(board.add_wall(Vector2i(side, 3), 6))
	assert(not board.reachable_geometry())
	var pipe := Game.BlockPipe.new(board)
	var cell := Vector2i(2, 2)
	assert(board.hit(cell, "D") == Level.Hit.BLOCK)
	pipe.impact(cell)
	pipe.commit()
	assert(pipe.stock == 8 and pipe.pending.has(cell))
	# Снимаем одну стену, открывая прямую к трубе. Ранее сбитая
	# клетка остаётся первой в очереди восстановления.
	board.walls.erase(Vector2i(0, 3))
	assert(board.hit(Vector2i(3, 2), "D") == Level.Hit.BLOCK)
	pipe.impact(Vector2i(3, 2))
	pipe.commit()
	assert(pipe.stock == 7 and pipe.flights[0].cell == cell)
	pipe.advance(1.0)
	assert(board.pipe_extra == 6 and board.cells.count("D") == 8)
	assert(board.blocks_left() == 14 and board.reachable_geometry())


func run() -> void:
	Progress.test_config = ConfigFile.new()
	closed_pipe()
	await volley()
	var packs := Packs.new()
	var check_plan := "plan" in OS.get_cmdline_user_args()
	var tested := 0
	var cleared := 0
	for n in PIPE_LEVELS:
		var board := packs.open_playable(n)
		assert(board and board.pipe_extra == 8 and board.generators.is_empty())
		assert(board.pipe_area.size == Vector2i(6, 6) and board.pipe_targets.size() >= 8)
		assert(Access.inspect(board).visible == Access.targets(board))
		assert(board.campaign_layouts.size() == 4)
		var total := board.blocks_left()
		if n == 102:
			assert(board.pipe_area.position == Vector2i(0, 14) and total == 716)
			assert(board.pipe_key == "D" and board.pipe_targets.size() == 131)
		for slot in 4:
			var cols: Array = board.campaign_layouts[slot].columns
			assert(PathQueues.balanced(PathQueues.demand(board), cols,
					{"columns":board.column_count, "pandas_min":25, "pandas_max":70}))
			assert(PathQueues.valid(cols) and Level.valid_pipes(cols))
			for pace in ([21, 27, 39] if check_plan else [27]):
				var game := await start_match(board, n, slot, 11000 + pace)
				var pipe: Game.BlockPipe = game.block_pipe
				assert(game.blocks_remaining == total and game.grid.blocks.size() == total - 8)
				assert(pipe.stock == 8 and pipe.counter.text == "8" and pipe.model.visible)
				assert((game.pipe_stock > 0) == (n == 180))
				var center := board.pipe_area.get_center()
				assert(pipe.model.position == Vector3(center.x, 0, center.y))
				if check_plan:
					var stats := await measure_loaded(game, n, pace)
					assert(stats.get("outcome") == "clear", str([n, slot, pace, last_outcome]))
					for frame in 36: await process_frame
					assert(game.grid.blocks.is_empty() and game.blocks_remaining == 0)
					assert(pipe.stock == 0 and pipe.flights.is_empty() and not pipe.model.visible)
					assert(game.level.pipe_extra == 0 and game.level.destroyed == total)
					cleared += 1
			tested += 1
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	unload_current_scene()
	for frame in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS трубы · очередей ", tested, ", прохождений ", cleared)
	quit()
