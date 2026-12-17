extends SceneTree

const Simulation = preload("res://tools/queue_simulation.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var vault := Level.new()
	vault.fill_map(["RRRRRR", "RRRRRR", "RRRRRR", "RRRRRR", "RRRRRR", "RRRRRR"])
	assert(vault.add_vault(Rect2i(2, 2, 2, 2), "Y"))
	assert(vault.blocks_left() == 32)
	var trial := vault.copy_board()
	trial.cache_lane_fronts()
	assert(trial.hit(Vector2i(0, 2), "R") == Level.Hit.BLOCK and trial.is_locked("Y"))
	assert(trial.hit(Vector2i(1, 2), "R") == Level.Hit.BLOCK and not trial.is_locked("Y"))
	assert(trial.freed == [Vector2i(2, 2)] and vault.is_locked("Y"))
	var board := Level.new()
	var rows := []
	for y in 12:
		rows.append("...R....B..." if y == 6 else "............")
	board.fill_map(rows)
	var cell := Vector2i(3, 6)
	assert(not board.add_cover(cell, 3))
	assert(board.add_cover(cell, 2))
	assert(not board.add_key(Vector2i.ZERO, "Y"))
	assert(board.add_key(cell, "Y"))
	assert(not board.add_key(Vector2i(8, 6), "Y"))
	var data := {"name":"Проверка","map":rows,"durability":{cell:3},"keys":{cell:"Y"}}
	var packs := preload("res://scripts/campaign_maps.gd").new(func(_n): return {40:data})
	var loaded: Level = packs.open(40)
	assert(loaded.covers == board.covers and loaded.keys == board.keys)
	var preview := board.copy_board()
	assert(preview.hit(cell, "B") == Level.Hit.MISS)
	for i in 2:
		assert(preview.hit(cell, "R") == Level.Hit.COVER)
		assert(preview.is_locked("Y") and preview.blocks_left() == 2)
	assert(preview.hit(cell, "R") == Level.Hit.BLOCK)
	assert(not preview.is_locked("Y") and board.is_locked("Y"))
	var red := {"color":"R","ammo":3,"hide":false}
	var blue := {"color":"B","ammo":1,"hide":false,"lock":"Y"}
	var cols: Array[Array] = [[blue], [red], []]
	var sim := Simulation.new()
	var rng := RandomNumberGenerator.new()
	assert(board.valid_locks(cols))
	assert(not board.valid_locks([[red]]))
	assert(not sim.play(board, [[blue,red],[],[]], Simulation.RANDOM, rng))
	for strategy in 4:
		assert(sim.play(board, cols, strategy, rng))
	var pair := [[blue.merged({"pair":1})],[red.merged({"pair":1})],[]]
	assert(sim.moves(pair, [], {}, board).is_empty())
	assert(not sim.moves(pair, [], {}, preview).is_empty())
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	var second := Vector2i(8, 6)
	board.cells[6 * board.size + 10] = "G"
	assert(board.add_key(second, "O"))
	cols[2].append({"color":"G","ammo":1,"hide":false,"lock":"O"})
	assert(sim.play(board, cols, Simulation.PLANNER, rng))
	board.index = 39
	board.column_count = 3
	board.campaign_layouts = [{"columns":cols}]
	board.cache_lane_fronts()
	Game.level_index = board.index
	Game.prepared_level = board
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	game.grid.toggle_shading()
	game.grid.toggle_shading()
	var locked: Shooter = game.columns[0][0]
	var last: Shooter = game.columns[2][0]
	assert(game.grid.cover_cells[cell].text == "3" and not locked.label.visible)
	assert(locked.lock_id == "Y" and game.grid.key_icons.has(cell))
	game.send_to_belt(locked)
	assert(game.pending.is_empty())
	game.booster_bar.use("pick")
	var charges := Progress.boosters("pick")
	game.pick_any(locked)
	assert(game.picking and Progress.boosters("pick") == charges and game.pending.is_empty())
	game.stop_picking()
	game.shuffle_columns()
	assert(game.columns[0][0] == locked)
	game.send_to_belt(game.columns[1][0])
	for frame in 600:
		await process_frame
		if locked.lock_id.is_empty():
			break
	assert(locked.lock_id.is_empty() and locked.label.visible and last.lock_id == "O")
	assert(game.grid.cover_cells.is_empty() and game.blocks_remaining == 2)
	game.send_to_belt(locked)
	for frame in 600:
		await process_frame
		if last.lock_id.is_empty():
			break
	assert(last.lock_id.is_empty() and game.grid.key_icons.is_empty())
	game.send_to_belt(last)
	for frame in 600:
		await process_frame
		if game.board_cleared:
			break
	assert(game.board_cleared)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for frame in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS keys")
	quit()
