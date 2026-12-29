extends SceneTree

const Maps = preload("res://scripts/campaign_maps.gd")
const Gallery = preload("res://tools/gallery.gd")
const Plan = preload("res://tools/schedule.gd")
const Links = preload("res://tools/linked_queues.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await check_maps(range(1, Level.count() + 1), 791, [30, 40, 55, 70, 85, 100, 110, 120, 140, 160, 171, 200])


func check_maps(numbers: Array, layout_count: int, lessons: Array) -> void:
	var packs := Maps.new()
	var plan := Plan.generate()
	var checked := 0
	var titles := {}
	var designs := {}
	for n: int in numbers:
		var stage: Dictionary = plan[n - 1]
		var board := packs.open_playable(n)
		assert(board != null and board.column_count == stage.columns, str(n))
		assert((Level.time_limit_for(n-1) > 0) == (stage.tier == "T"))
		assert(Level.Campaign.describe(n).difficulty == ("M" if stage.tier == "T" else stage.tier))
		var art: Dictionary = Gallery.card(n) if n <= 80 else Maps.read_pack(n - (n - 1) % Maps.PACK_SIZE)[n]
		assert(not titles.has(art.name) and not designs.has(str(art.map)), str(n))
		titles[art.name] = true
		designs[str(art.map)] = true
		if n > 80:
			var metrics := Gallery.Art.measure(art.map)
			assert(metrics.blocks >= (350 if n <= 100 else 450) and metrics.blocks <= (1250 if n <= 100 else 1500))
			assert(metrics.counts.size() >= 5 and metrics.counts.size() <= (9 if n <= 100 else 11))
			assert(metrics.visible.size() >= 2 and metrics.dominant*100 <= Gallery.Art.limit(n)*metrics.blocks, str(n))
			print("art,",n,",",art.name,",",metrics.blocks,",",metrics.counts.size(),",",metrics.dominant,",",metrics.largest,",",metrics.visible.size())
		var ref := Level.new()
		ref.fill_map(art.map)
		for origin in board.vaults:
			assert(ref.add_vault(board.vaults[origin], board.keys[origin]))
		if not board.sources.is_empty():
			var raw: Dictionary = Maps.read_pack(n - (n - 1) % Maps.PACK_SIZE)[n]
			assert(Maps.GeneratorBank.new().configure(ref, raw.block_pipes))
		elif board.pipe_extra:
			assert(ref.add_block_pipe(board.pipe_area.position, board.pipe_key))
		assert(board.cells == ref.cells and board.name == art.name)
		var seen := {}
		for entry in board.campaign_layouts:
			var cols: Array = entry.columns
			assert(cols.size() == stage.columns and Links.valid(cols) and board.valid_locks(cols))
			assert(Level.valid_pipes(cols))
			if n in [176, 190, 194, 197]:
				assert(cols.filter(func(c): return c.back().get("pipe", false)).size() == 3)
			var has_pipe := cols.any(func(c): return c.back().get("pipe", false))
			assert(has_pipe == (n in [171, 176, 180, 185, 190, 194, 197]))
			var order := str(cols.map(func(col): return col.map(func(item): return item.color)))
			assert(not seen.has(order), str(n))
			seen[order] = true
			var totals := {}
			var link := 0
			for col in cols:
				assert(not col[0].hide)
				for item in col:
					assert(item.ammo >= Level.MIN_AMMO and Level.COLORS.has(item.color))
					totals[item.color] = totals.get(item.color,0) + item.ammo
					link = maxi(link,item.get("group_size",0))
			if n in [58, 75, 77, 92]:
				assert(stage.link == 0)
				var sizes := []
				for column in cols:
					for pawn in column:
						if pawn.get("link_order", -1) == 0:
							sizes.append(pawn.group_size)
				sizes.sort()
				var expected := [3]
				if n == 58:
					expected = [2, 3]
				elif n == 92:
					expected = [2] if seen.size() == 2 else []
				assert(sizes == expected, str([n, seen.size(), sizes]))
			else:
				assert(link == stage.link)
			if n > 80:
				var count := 0
				for col in cols:
					count += col.size()
				assert(count >= (20 if n <= 100 else 25) and count <= (55 if n <= 100 else 70))
			for cell in board.covers:
				totals[board.get_cell(cell.x, cell.y)] -= board.covers[cell]
			for span in board.gates:
				totals[board.get_cell(span.position.x, span.position.y)] -= board.gates[span]
			if not board.sources.is_empty():
				for source in board.sources:
					totals[source.key] -= source.left
			elif board.pipe_extra:
				totals[board.pipe_key] -= board.pipe_extra
			var barriers := board.barrier_cost()
			for color in barriers:
				totals[color] -= barriers[color]
			for cell in board.generators:
				totals[board.get_cell(cell.x, cell.y)] -= board.generators[cell]
			for color in Level.COLORS:
				assert(board.cells.count(color) == totals.get(color,0), str([n, color]))
			checked += 1
		assert(seen.size() == stage.layouts)
	assert(checked == layout_count)
	print("PASS ", checked, " layouts, art, links, ammo")
	for n: int in lessons:
		for i in 4:
			Progress.test_config = ConfigFile.new()
			Progress.write("campaign_layout_%d" % (n-1), i)
			for kind in BoosterBar.KINDS:
				Progress.take_booster_gift(kind.id)
			Game.level_index = n - 1
			change_scene_to_file("res://scenes/game.tscn")
			await scene_changed
			var game: Game = current_scene
			for frame in 8: await process_frame
			var guide := game.tutorial
			assert(guide.owns_pause and guide.focus.has_area() and not guide.focus.intersects(guide.bubble.get_rect()))
			for viewport in [Vector2i(320,568), Vector2i(1280,720), Vector2i(405,820)]:
				root.size = viewport
				for frame in 6: await process_frame
				assert(not guide.focus.intersects(guide.bubble.get_rect()))
				assert(guide.bubble.position.y > game.header.get_global_rect().end.y)
			var focus := guide.focus
			assert(game.time_label == null and game.booster_bar.next_gift() == "")
			guide.advance()
			assert(guide.target != null and guide.step == Tutorial.Step.PRACTICE, str([n,i]))
			var field := {30:"covers", 40:"keys", 55:"barrier_lengths", 70:"sources", 85:"hidden_blocks", 100:"snake", 140:"covers", 200:"ice"}
			if n in [110, 120, 160, 171]:
				assert(game.launch_order(guide.target).size() == {110:4, 120:1, 160:5, 171:1}[n])
				var stock := game.pipe_stock
				if n == 171:
					assert(game.pipes.has(guide.target.column))
				var blocks := game.level.blocks_left()
				guide.hit_area.pressed.emit()
				assert(not paused)
				for frame in 600:
					await process_frame
					if game.level.blocks_left() < blocks:
						break
				assert(game.level.blocks_left() < blocks)
				if n == 171:
					assert(game.pipe_stock < stock)
				print("PASS lesson ", n, "/", i + 1)
				continue
			var initial: Variant = game.level.get(field[n]).duplicate(true)
			assert(not initial.is_empty())
			if n == 30:
				assert(initial.keys().any(func(cell):
					return game.level.get_cell(cell.x, cell.y) == guide.target.color and focus.has_point(game.camera.unproject_position(game.grid.cell_to_world(cell)))))
			guide.hit_area.pressed.emit()
			assert(not paused)
			for frame in 1200:
				await process_frame
				if game.level.get(field[n]) != initial and game.grid.key_icons.is_empty():
					break
			assert(game.level.get(field[n]) != initial)
			if n == 200:
				assert(game.level.ice.get(initial.keys()[0], 0) < initial.values()[0])
			if n == 40:
				assert(game.level.keys.is_empty() and game.grid.key_icons.is_empty())
				for col in game.columns:
					for s in col: assert(s.lock_id.is_empty())
			print("PASS lesson ", n, "/", i + 1)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for frame in 15:
		OS.delay_msec(15)
		await process_frame
	quit()
