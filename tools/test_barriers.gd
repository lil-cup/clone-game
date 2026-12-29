extends SceneTree

const Packs = preload("res://scripts/campaign_maps.gd")
const Builder = preload("res://tools/path_queues.gd")
const Access = preload("res://tools/block_access.gd")
const Solver = preload("res://tools/campaign_queues.gd")


func _initialize() -> void:
	run.call_deferred()


# Кэш хранит мозаичную цель. Закрытые линии должны совпадать у симулятора
# без кэша, у игровой сцены и у втягивающейся модели при любой ориентации.
func check_sides() -> bool:
	var model := preload("res://scripts/barrier_view.gd").new()
	for count in range(1, 5):
		for flip in [false, true]:
			var specs := []
			var visuals := []
			for side in count:
				var spec := {"side": Level.BARRIER_SIDES[side], "key": "V", "reverse": flip != (side % 2 == 0)}
				specs.append(spec)
				visuals.append({"side": spec.side, "reverse": spec.reverse, "color": Level.COLORS.V})
			var board := Level.new()
			board.fill_map(["RRRRRR", "RRRRRR", "RRRRRR", "RRRRRR", "RRRRRR", "RRRRRR"])
			assert(board.set_barriers(specs))
			assert(not board.set_barriers([specs[0], specs[0]]) and not board.set_barriers([]))
			assert(not board.set_barriers([{"side": "left", "key": "X"}]))
			assert(not board.add_wall(Vector2i.ZERO, 1))
			assert(board.barrier_cost() == {"V": count * board.size})
			assert(model.configure(Vector2i.ONE * board.size, visuals))
			var plain := board.copy_board()
			board.cache_lane_fronts()
			var total := board.blocks_left()
			for step in board.size:
				assert(Access.inspect(board).visible == Access.targets(board))
				for side in count:
					var edge: String = Level.BARRIER_SIDES[side]
					var aim := Vector2i(-1, -1)
					for lane in board.size:
						var target := board.first_block(side, lane)
						assert(plain.first_block(side, lane) == target)
						assert((target.x >= board.size) == model.blocks(edge, board.barrier_lane(side, lane)))
						if target.x >= board.size:
							aim = target
					assert(aim.x == board.size + side)
					assert(board.hit(aim, "R") == Level.Hit.MISS)
					assert(not model.hit(edge, Level.COLORS.R))
					assert(model.hit(edge, Level.COLORS.V, board.barrier_lane(side, aim.y)))
					assert(board.hit(aim, "V") == Level.Hit.BARRIER)
					assert(plain.hit(aim, "V") == Level.Hit.BARRIER)
					assert(board.barrier_lengths[side] == model.remaining(edge))
					assert(board.blocks_left() + board.destroyed == total)
					assert(board.cells.count("R") == 36)
			model.advance(1.0)
			for side in count:
				assert(not model.get_gate(Level.BARRIER_SIDES[side]).visible)
			assert(board.barrier_cost().is_empty())
			assert(Access.targets(board) == {"R": 20})
	model.free()
	return true


# Проверяем и прямые, и повороты. На повороте заглушка может задеть
# внутренний бортик даже при достаточном зазоре вдоль каждой из сторон.
func check_geometry(board: Level) -> bool:
	var grid := Board.new()
	root.add_child(grid)
	grid.build_level(board, Game.FIELD)
	var belt := Conveyor.new()
	var corner := belt.gap + belt.road_width * 0.5 - belt.corner_radius
	var radius := belt.gap - Conveyor.RAIL_WIDTH * 0.5 - corner
	belt.free()
	var center := Vector2.ONE * (Game.FIELD * 0.5 + corner)
	for side in 4:
		if not board.barrier_lengths[side]:
			continue
		var arm := grid.barriers.get_gate(Level.BARRIER_SIDES[side])
		for lane in board.size:
			var target := grid.cell_to_world(board.first_block(side, lane))
			var local := arm.to_local(target)
			assert(absf(local.z) < 0.0001 and is_equal_approx(local.y, Board.BarrierView.AXLE_HEIGHT))
		for part: MeshInstance3D in arm.get_children():
			for surface in part.mesh.get_surface_count():
				for vertex in part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					var point := part.to_global(vertex)
					var offset := Vector2(absf(point.x), absf(point.z)) - center
					assert(offset.max(Vector2.ZERO).length() < radius)
	grid.free()
	return true


func check_campaign() -> bool:
	var packs := Packs.new()
	var solver := Solver.new()
	for n in [106, 114, 116, 195, 197]:
		var board := packs.open_playable(n)
		assert(board and board.gates.is_empty() and not board.barrier_cost().is_empty())
		assert(check_geometry(board))
		var original := Level.new()
		original.fill_map(packs._maps[n].map)
		assert(board.cells == original.cells)
		var total := original.blocks_left()
		for value in board.barrier_cost().values():
			total += value
		assert(board.blocks_left() == total)
		if n == 106:
			assert(total == 1152 and board.barrier_keys == ["Y", "P", "V", "D"])
		var demand := Builder.demand(board)
		assert(Access.inspect(board).visible == Access.targets(board))
		assert(board.campaign_layouts.size() == 4)
		var seen := {}
		for entry in board.campaign_layouts:
			var columns: Array[Array] = []
			columns.assign(entry.columns)
			assert(Level.valid_pipes(columns))
			if n == 197:
				assert(columns.filter(func(col): return col.back().get("pipe", false)).size() == 3)
			var ammo := {}
			for column in columns:
				for item in column:
					assert(Level.COLORS.has(item.color) and item.ammo >= Level.MIN_AMMO)
					ammo[item.color] = ammo.get(item.color, 0) + item.ammo
			assert(ammo == demand and solver.solved(board, columns, entry.proof))
			var order := str(columns.map(func(col): return col.map(func(item): return item.color)))
			assert(not seen.has(order))
			seen[order] = true
	return true


func run() -> void:
	if not check_sides() or not check_campaign():
		quit(1)
		return
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	# Один цвет для проверки победы и нескольких попаданий в одном кадре.
	var board := Level.new()
	var rows := []
	for i in 12:
		rows.append("R".repeat(12))
	board.fill_map(rows)
	assert(board.set_barriers([{"side":"right", "key":"R"}, {"side":"top", "key":"R", "reverse":true}]))
	board.cache_lane_fronts()
	board.column_count = 3
	board.index = 105
	board.campaign_layouts = [{"columns":[[{"color":"R","ammo":168,"hide":false}], [], []]}]
	Game.level_index = board.index
	Game.prepared_level = board
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	var bars := game.grid.barriers
	assert(game.grid.blocks.size() == 144 and game.blocks_remaining == 168)
	var panda: Shooter = game.columns[0][0]
	game.send_to_belt(panda)
	var observed := false
	for frame in 2400:
		await process_frame
		assert(game.blocks_remaining == board.blocks_left())
		if game.board_cleared:
			break
		for shot in game.flying_bullets:
			if shot.impact != Level.Hit.BARRIER:
				continue
			var side := shot.cell.x - board.size
			var endpoint := game.grid.to_local(shot.target)
			assert((endpoint.x > board.size if side == 1 else endpoint.z < 0))
			assert(bars.remaining(Level.BARRIER_SIDES[side]) > board.barrier_lengths[side])
			observed = true
		if panda.state == Shooter.State.IN_SLOT:
			game.send_to_belt(panda)
	assert(observed and game.board_cleared and board.destroyed == 168)
	for i in 36:
		await process_frame
	assert(game.grid.blocks.is_empty())
	for side in ["top", "right"]:
		assert(bars.remaining(side) == 0 and not bars.get_gate(side).visible)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS шлагбаумы, 5 карт и 20 очередей, игровая сцена")
	quit()
