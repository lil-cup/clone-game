extends SceneTree

func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("completed", 67)
	Progress.write("coins", 150)
	assert(Level.count() == 200)
	assert(Progress.completed() == 0 and Progress.coins() == 150)
	Progress.complete(0)
	assert(Progress.completed() == 1 and Progress.read("completed") == 67)
	var packs := preload("res://scripts/campaign_maps.gd").new()
	var builder := preload("res://tools/campaign_queues.gd").new()
	var total := 0
	for n in range(1, Level.count() + 1):
		var level := packs.open_playable(n)
		assert(level != null, str(n))
		assert((Level.time_limit_for(n-1) > 0) == (n in Level.Campaign.SECONDS))
		for entry in level.campaign_layouts:
			var cols := level.attempt_columns()
			assert(builder.solved(level, cols, entry.proof), str(n))
			if n in [50, 110, 160]:
				var size: int = {50: 3, 110: 4, 160: 5}[n]
				assert(cols.filter(func(c): return c[0].get("group_size", 1) == size).size() == size)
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
			if n == 41:
				assert(linked == 0 and hidden == 0)
			if n == 65:
				assert(cols.all(func(c): return c.size() >= 7))
				assert(cols.any(func(c): return not c[1].hide and c[0].color != c[1].color and not c[0].has("pair") and not c[1].has("pair")))
			if n == 61:
				assert(linked == 0 and hidden in [1, 2, 3])
			total += 1
	assert(total == 791)
	print("PASS 200 карт, 791 раскладка")
	quit()
