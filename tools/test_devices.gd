extends SceneTree

const Simulation = preload("res://tools/queue_simulation.gd")
const Maps = preload("res://scripts/campaign_maps.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var shared := Level.new()
	shared.fill_map(["GG", "GG"])
	var span := Rect2i(0, 0, 2, 2)
	assert(shared.add_dispenser(span, 2))
	assert(shared.hit(Vector2i.ONE, "R") == Level.Hit.MISS)
	assert(shared.hit(Vector2i.ONE, "G") == Level.Hit.REFILL)
	assert(shared.generators[Vector2i.ZERO] == 1 and shared.blocks_left() == 5)
	assert(shared.hit(Vector2i(0, 1), "G") == Level.Hit.REFILL)
	assert(shared.generators.is_empty() and shared.blocks_left() == 4)
	assert(shared.hit(Vector2i.ONE, "G") == Level.Hit.BLOCK)
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	var rows := []
	for y in 12:
		rows.append("...RR...R..." if y == 6 else "............")
	var gate := Rect2i(3, 6, 2, 1)
	var source := Vector2i(8, 6)
	var data := {"name":"Ворота", "map":rows, "columns":3, "gates":{gate:2}, "generators":{source:2}}
	var packs := Maps.new(func(_n): return {70:data})
	var board: Level = packs.open(70)
	assert(board.blocks_left() == 5)
	assert(not board.add_cover(source) and not board.add_key(gate.position, "Y"))
	assert(not board.add_gate(gate, 1) and not board.add_generator(Vector2i.ZERO, 1))
	data.generators[source] = -1
	assert(packs.open(70) == null)
	data.generators = {gate.position:1}
	assert(packs.open(70) == null)
	board.cache_lane_fronts()
	var copy := board.copy_board()
	assert(copy.hit(gate.position, "Y") == Level.Hit.MISS)
	assert(copy.hit(gate.position, "R") == Level.Hit.GATE)
	assert(not copy.gate_at(gate.position).has_area())
	assert(copy.hit(gate.position + Vector2i.RIGHT, "R") == Level.Hit.GATE)
	assert(copy.gates.is_empty() and copy.blocks_left() == 5)
	for i in 2:
		assert(copy.hit(source, "R") == Level.Hit.REFILL)
		assert(copy.first_block(0, 8) == source)
	assert(copy.destroyed == 2 and copy.blocks_left() == 3)
	assert(copy.hit(source, "R") == Level.Hit.BLOCK and copy.first_block(0, 8).x < 0)
	assert(board.gates[gate] == 2 and board.generators[source] == 2)
	var rng := RandomNumberGenerator.new()
	var sim := Simulation.new()
	assert(sim.total_ammo(board.generate_shooters(rng)) == 7)
	var columns: Array[Array] = [[{"color":"R","ammo":6,"hide":false}], [], []]
	assert(not sim.play(board, columns, Simulation.RANDOM, rng))
	columns[0][0].ammo = 7
	for strategy in 4:
		assert(sim.play(board, columns, strategy, rng))
	board.campaign_layouts = [{"columns":columns}]
	Game.level_index = board.index
	Game.prepared_level = board
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	assert(game.grid.counters.size() == 3)
	assert(game.grid.counters[source].text == "2")
	assert(game.grid.counters[gate.position] == game.grid.counters[gate.position + Vector2i.RIGHT])
	var panda: Shooter = game.columns[0][0]
	game.send_to_belt(panda)
	for frame in 1200:
		await process_frame
		assert(game.blocks_remaining == board.blocks_left())
		if game.board_cleared:
			break
		if panda.state == Shooter.State.IN_SLOT:
			game.send_to_belt(panda)
	assert(game.board_cleared and board.destroyed == 5)
	for frame in 20:
		await process_frame
	assert(game.grid.blocks.is_empty() and game.grid.counters.is_empty())
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for frame in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS devices")
	quit()
