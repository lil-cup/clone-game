extends SceneTree

func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("completed", 67)
	Progress.write("coins", 150)
	assert(Level.count() == 80)
	assert(Progress.completed() == 0 and Progress.coins() == 150)
	Progress.complete(0)
	assert(Progress.completed() == 1 and Progress.read("completed") == 67)
	var packs := preload("res://scripts/campaign_maps.gd").new()
	var builder := preload("res://tools/campaign_queues.gd").new()
	var total := 0
	for n in range(1, Level.count() + 1):
		var level := packs.open_playable(n)
		assert(level != null, str(n))
		assert((Level.time_limit_for(n-1) > 0) == (n in [60, 80]))
		for entry in level.campaign_layouts:
			var cols := level.attempt_columns()
			assert(builder.solved(level, cols, entry.proof), str(n))
			if n == 55:
				assert(cols.filter(func(c): return c[0].get("group_size", 1) == 3).size() == 3)
			var hidden := 0
			var linked := 0
			for col in cols:
				for item in col:
					hidden += int(item.hide)
					linked += int(item.has("pair"))
					assert(item.color in Level.COLORS)
					if n == 40:
						assert(not item.has("pair"))
			if n == 40:
				assert(level.valid_locks(cols) and level.keys.size() == 1)
			if n == 60:
				assert(level.blocks_left() in range(500, 651) and linked == 2 and hidden in [1, 2, 3])
			if n == 70:
				assert(cols.all(func(c): return c.size() >= 7))
				assert(cols.any(func(c): return not c[1].hide and c[0].color != c[1].color and not c[0].has("pair") and not c[1].has("pair")))
			if n == 80:
				assert(level.blocks_left() in range(650, 851) and linked == 5 and hidden > 0)
			total += 1
	assert(total == 311)
	print("PASS 80 карт, 311 раскладка")
	quit()
