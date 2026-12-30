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
	var rows := []
	for y in 12:
		rows.append("............")
	rows[5] = "....RRR.B..."
	rows[6] = "....BBB....."
	var box := Rect2i(4, 5, 3, 2)
	var data := {"name":"Яйца", "map":rows, "columns":3, "egg_boxes":[box],
		"walls":{Vector2i(0, 1):4, Vector2i(3, 3):3}}
	var packs := Maps.new(func(_n): return {70:data})
	var shells := Level.new()
	shells.fill_map(["RR", "BB"])
	assert(shells.add_egg_box(Rect2i(0,0,2,2), 2))
	var tray := Board.new()
	root.add_child(tray)
	tray.build_level(shells, 2.0)
	assert(shells.hit(Vector2i.ZERO, "R") == Level.Hit.COVER)
	tray.remove_cover(Vector2i.ZERO)
	assert(tray.trays.values()[0].scars.has(Vector2i.ZERO) and shells.blocks_left() == 4)
	assert(shells.hit(Vector2i.ZERO, "R") == Level.Hit.BLOCK)
	tray.remove_block(Vector2i.ZERO)
	assert(tray.trays.values()[0].scars.is_empty() and shells.blocks_left() == 3)
	tray.queue_free()
	var board: Level = packs.open(70)
	assert(board != null and board.blocks_left() == 7)
	for walls in [{Vector2i(4, 0):1}, {Vector2i(2, 11):2}, {Vector2i.ZERO:0},
			{Vector2i.ZERO:3, Vector2i(0, 1):1}, {Vector2i.ZERO:"3"},
			{Vector2i(0, 5):1, Vector2i(2, 6):1}]:
		data.walls = walls
		assert(packs.open(70) == null)
	data.walls = {}
	for boxes in [[box, box], [Rect2i(4, 5, 1, 1)], [Rect2i(3, 5, 2, 2)], [1]]:
		data.egg_boxes = boxes
		assert(packs.open(70) == null)
	assert(not board.add_cover(box.position) and not board.add_key(box.position, "Y"))
	for cached in [false, true]:
		var probe := board.copy_board()
		if cached:
			probe.cache_lane_fronts()
		assert(probe.first_block(0, 4).x < 0 and probe.first_block(3, 5).x < 0)
		assert(probe.first_block(2, 7) == box.position)
		assert(probe.hit(box.position, "B") == Level.Hit.MISS)
		for x in range(4, 7):
			assert(probe.hit(Vector2i(x, 5), "R") == Level.Hit.BLOCK)
			assert(probe.first_block(2, 11 - x).x < 0)
		assert(probe.egg_counts[box] == 3 and probe.blocks_left() == 4)
		assert(probe.hit(Vector2i(8, 5), "B") == Level.Hit.BLOCK)
		assert(probe.first_block(1, 6).x < 0)
		for x in range(4, 7):
			assert(probe.hit(Vector2i(x, 6), "B") == Level.Hit.BLOCK)
		assert(probe.blocks_left() == 0 and probe.egg_cells.is_empty())
	var pair := Level.new()
	pair.fill_map(["RR.BB", "RR.BB", "...BB"])
	var first := Rect2i(0, 1, 2, 2)
	var second := Rect2i(3, 1, 2, 3)
	assert(pair.add_egg_box(first) and pair.add_egg_box(second))
	pair.cache_lane_fronts()
	assert(pair.simulate_laps("R", 10) == 4)
	assert(pair.egg_counts == {second:6} and pair.egg_cells.size() == 6)
	assert(pair.simulate_laps("B", 10) == 6 and pair.blocks_left() == 0)
	pair.fill_map(["R"])
	assert(pair.egg_cells.is_empty() and pair.egg_counts.is_empty())
	for side in 4:
		assert(pair.add_wall(Vector2i(side, 0), 1))
		assert(pair.first_block(side, 0).x < 0)
	assert(not pair.reachable_geometry())
	pair.fill_map(["R"])
	assert(pair.walls.is_empty() and pair.reachable_geometry())
	var extra := Level.new()
	extra.fill_map(["RRR", "RRB", "RRR"])
	assert(extra.add_egg_box(Rect2i(0, 0, 2, 2)))
	assert(extra.add_wall(Vector2i(1, 1), 1))
	assert(extra.add_wall(Vector2i(0, 2), 1))
	assert(extra.add_wall(Vector2i(2, 0), 1))
	assert(extra.add_hidden(Vector2i(2, 1)))
	extra.cache_lane_fronts()
	for cell in [Vector2i(0, 1), Vector2i(1, 1), Vector2i.ZERO, Vector2i(1, 0)]:
		assert(extra.hit(cell, "R") == Level.Hit.BLOCK)
	assert(extra.revealed == [Vector2i(2, 1)] and extra.first_block(3, 1) == Vector2i(2, 1))
	board.cache_lane_fronts()
	var sim := Simulation.new()
	var rng := RandomNumberGenerator.new()
	assert(sim.total_ammo(board.generate_shooters(rng)) == 7)
	var columns: Array[Array] = [[{"color":"R","ammo":3,"hide":false}], [{"color":"B","ammo":3,"hide":false}], []]
	assert(not sim.play(board, columns, Simulation.RANDOM, rng))
	columns[1][0].ammo = 4
	for strategy in 4:
		assert(sim.play(board, columns, strategy, rng))
	assert(board.egg_counts[box] == 6)
	board.campaign_layouts = [{"columns":columns}]
	Game.level_index = board.index
	Game.prepared_level = board
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	assert(game.grid.pockets.size() == 6 and game.grid.trays[box].shells.size() == 6)
	var timber := 0
	for part in game.grid.get_children():
		if part.name.begins_with("WallWood"):
			timber += part.multimesh.instance_count
	assert(timber == 4)  # Четыре и три линии закрыты двумя парами секций.
	assert(game.crack_sound and game.break_sound)
	var red: Shooter = game.columns[0][0]
	var blue: Shooter = game.columns[1][0]
	game.send_to_belt(red)
	var partial := false
	for frame in 1800:
		await process_frame
		assert(game.blocks_remaining == board.blocks_left())
		if game.board_cleared:
			break
		if not partial and game.grid.eggs_left.get(box) == 3:
			assert(game.grid.pockets.size() == 6)
			partial = true
			game.send_to_belt(blue)
		for panda in [red, blue]:
			if is_instance_valid(panda) and panda.state == Shooter.State.IN_SLOT:
				game.send_to_belt(panda)
	assert(partial and game.board_cleared and board.destroyed == 7)
	for frame in 20:
		await process_frame
	assert(game.grid.blocks.is_empty() and game.grid.trays.is_empty() and game.grid.pockets.is_empty())
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for frame in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS walls and eggs")
	quit()
