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
	var sheet := Level.new()
	sheet.fill_map(["RRRR", "RBBR", "RBBR", "RRRR"])
	assert(sheet.add_glacier(Rect2i(1,1,2,2), 2))
	var frozen := Vector2i(2, 2)
	assert(sheet.hit(frozen, "B") == Level.Hit.MISS)
	var twin := sheet.copy_board()
	assert(twin.hit(Vector2i.ZERO, "R") == Level.Hit.BLOCK)
	assert(twin.hit(frozen, "B") == Level.Hit.MISS)
	assert(twin.hit(Vector2i(1,0), "R") == Level.Hit.BLOCK)
	assert(twin.hit(frozen, "B") == Level.Hit.BLOCK)
	assert(sheet.ice[Vector2i.ONE] == 2)
	var small := Level.new()
	small.fill_map(["RY.", "RBG", ".R."])
	var center := Vector2i.ONE
	assert(small.add_ice(center, 4))
	assert(not small.add_key(center, "Y") and not small.add_cover(center))
	assert(small.add_generator(Vector2i(1, 0), 1))
	assert(small.add_cover(Vector2i(0, 1)))
	assert(small.hit(Vector2i.ZERO, "R") == Level.Hit.BLOCK)
	assert(small.hit(Vector2i(0, 1), "R") == Level.Hit.COVER)
	assert(small.hit(Vector2i(1, 0), "Y") == Level.Hit.REFILL)
	assert(small.ice[center] == 4 and small.melted.is_empty())
	for side in Level.NEIGHBORS:
		var cell: Vector2i = center + side
		assert(small.hit(center, "B") == Level.Hit.MISS)
		assert(small.hit(cell, small.get_cell(cell.x, cell.y)) == Level.Hit.BLOCK)
		assert(small.melted == [center])
	assert(small.ice.is_empty() and small.hit(center, "B") == Level.Hit.BLOCK)
	var rows := []
	for y in 12:
		rows.append("............")
	rows[5] = "...RRBGYT..."
	rows[6] = "...RRBGYO..."
	var data := {"name":"Лёд", "map":rows, "columns":3}
	var packs := Maps.new(func(_n): return {70:data})
	var a := Vector2i(5, 5)
	var b := Vector2i(5, 6)
	var c := Vector2i(6, 5)
	for bad in [{a:0}, {a:"2"}, {a:4}, {a:3,b:3}, {Vector2i.ZERO:1}]:
		data.ice = bad
		assert(packs.open(70) == null)
	data.ice = {a:1, b:2, c:1, Vector2i(6, 6):1}
	var board: Level = packs.open(70)
	assert(board != null and board.ice.size() == 4)
	board.cache_lane_fronts()
	var probe := board.copy_board()
	assert(probe.simulate_lap("B", 2) == 0)
	assert(probe.simulate_laps("R", 4) == 4)
	assert(probe.ice[b] == 1 and not probe.ice.has(a))
	assert(probe.simulate_laps("B", 2) == 2 and probe.ice.is_empty())
	assert(board.ice[b] == 2)
	var sim := Simulation.new()
	var rng := RandomNumberGenerator.new()
	assert(not sim.visible_counts(board).has("B"))
	assert(sim.total_ammo(board.generate_shooters(rng)) == 12)
	var first := {"color":"R","ammo":4,"hide":false}
	var next := {"color":"B","ammo":2,"pipe":true}
	var line := [first, next, {"color":"G","ammo":2,"pipe":true}, {"color":"Y","ammo":2,"pipe":true},
		{"color":"T","ammo":1,"pipe":true}, {"color":"O","ammo":1,"pipe":true}]
	var columns: Array[Array] = [line, [], []]
	assert(Level.valid_pipes(columns))
	for bad in [[next, first], [next.merged({"pair":1})], [next.merged({"lock":"Y"})],
			[{"pipe":true,"color":"Q","ammo":2}], [{"pipe":true,"color":"R","ammo":0}]]:
		assert(not Level.valid_pipes([bad]))
	for strategy in 4:
		assert(sim.play(board, columns, strategy, rng))
	var short: Array[Array] = [line.slice(0, 5), [], []]
	assert(not sim.play(board, short, Simulation.RANDOM, rng))
	board.campaign_layouts = [{"columns":columns}]
	Game.level_index = board.index
	Game.prepared_level = board
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	assert(game.grid.frost.size() == 4 and game.pipe_stock == 5 and not game.endgame())
	var col: int = game.pipes.keys()[0]
	var pipe := game.pipes[col]
	assert(pipe.counter.text == "5" and game.columns[col].size() == 1)
	assert(game.pick_in_columns(pipe.position) == null)
	var stored := pipe.stock.duplicate(true)
	game.shuffle_columns()
	assert(pipe.stock == stored)
	var played := ""
	for frame in 2400:
		await process_frame
		if game.board_cleared:
			break
		if game.on_belt_count() > 0:
			continue
		var waiting := false
		for panda in game.slots:
			if panda:
				waiting = true
				if panda.state == Shooter.State.IN_SLOT:
					game.send_to_belt(panda)
				break
		if waiting or game.columns[col].is_empty():
			continue
		var front: Shooter = game.columns[col][0]
		played += front.color
		game.send_to_belt(front)
		assert(game.pipe_stock == maxi(0, 5 - played.length()))
		if game.pipe_stock:
			assert(pipe.counter.text == str(game.pipe_stock))
	assert(played == "RBGYTO" and game.board_cleared)
	for frame in 20:
		await process_frame
	assert(game.grid.blocks.is_empty() and game.grid.frost.is_empty() and game.pipes.is_empty())
	assert(not is_instance_valid(pipe) and game.blocks_remaining == 0 and line.size() == 6)
	await paired_outlets(rows)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for frame in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS pipes and ice")
	quit()


func paired_outlets(rows: Array) -> void:
	var board := Level.new()
	board.fill_map(rows)
	board.cache_lane_fronts()
	board.index = 69
	board.column_count = 3
	var left := {"color":"R","ammo":4,"hide":false,"pair":1}
	var right := {"color":"B","ammo":2,"hide":false,"pair":1}
	var green := {"color":"G","ammo":2,"pipe":true}
	var yellow := {"color":"Y","ammo":2,"pipe":true}
	var last := [{"color":"T","ammo":1,"pipe":true},{"color":"O","ammo":1,"pipe":true}]
	var columns: Array[Array] = [[left, green], [right, yellow], last]
	assert(Level.valid_pipes(columns))
	var sim := Simulation.new()
	assert(sim.play(board, columns, Simulation.PLANNER, RandomNumberGenerator.new()))
	board.campaign_layouts = [{"columns":columns}]
	Game.prepared_level = board
	Game.level_index = board.index
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	assert(game.pipe_stock == 3 and game.pipes.size() == 3)
	var red: Shooter
	var blue: Shooter
	for col in game.columns:
		match col[0].color:
			"R": red = col[0]
			"B": blue = col[0]
			"T": assert(game.pipes[col[0].column].stock[0].color == "O")
	var a := red.column
	var b := blue.column
	var charges := Progress.boosters("pick")
	game.booster_bar.use("pick")
	game.belt_limit = 1
	game.pick_any(red)
	assert(game.pipe_stock == 3 and game.picking and Progress.boosters("pick") == charges)
	game.belt_limit = 5
	game.pick_any(red)
	assert(game.pipe_stock == 1 and game.pipes.size() == 1)
	assert(game.columns[a][0].color == "G" and game.columns[b][0].color == "Y")
	assert(game.pending.size() == 2 and Progress.boosters("pick") == charges - 1)
