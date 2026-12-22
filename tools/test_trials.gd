extends "res://tools/measure_difficulty.gd"

const Trials = preload("res://scripts/trials.gd")

func run() -> void:
	var profile := ConfigFile.new()
	Progress.test_config = profile
	Progress.write("campaign_completed", 6)
	Progress.write("coins", 135)
	var saved := profile.encode_to_text()
	for id in Trials.CARDS.size():
		var card: Dictionary = Trials.CARDS[id]
		var board := Trials.make_level(id)
		assert(board.blocks_left() >= 450 and board.blocks_left() <= 1500)
		var colors := {}
		for key in Level.COLORS:
			if board.cells.has(key):
				colors[key] = board.cells.count(key)
				assert(colors[key] <= 0.29 * board.blocks_left())
		assert(colors.size() >= 5 and colors.size() <= 11)
		for layout in card.layouts:
			var totals := {}
			var count := 0
			for c in layout.columns:
				assert(not c[0].hide)
				for s in c:
					count += 1
					assert(s.ammo >= Level.MIN_AMMO and s.color in Level.COLORS)
					totals[s.color] = totals.get(s.color, 0) + s.ammo
			assert(count >= 25 and count <= 70 and totals == colors)
			var typed: Array[Array] = []
			typed.assign(layout.columns)
			assert(preload("res://tools/campaign_queues.gd").new().solved(board, typed, layout.proof))
		assert(card.layouts.size() == 4)
		Trials.begin(id)
		for variant in 4:
			var scores := []
			var times := []
			for interval in INTERVALS:
				var record := await measure(Trials.STAGE, variant, interval)
				assert(not record.is_empty(), str([id, variant, interval]))
				var game := current_scene as Game
				assert(game.level.name == card.name and game.board_cleared)
				assert((game.time_label != null) == (card.seconds > 0))
				scores.append(record.raw)
				if card.seconds > 0:
					times.append(snappedf(game.time_left, 0.1))
			print("trial ", id, " ", variant + 1, " raw ", Model.mean(scores), " remaining ", times)
		Trials.close()
		assert(Progress.test_config == profile and profile.encode_to_text() == saved)
	Trials.return_to_list = false
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS 5 trials / 20 layouts / 100 runs")
	quit()
