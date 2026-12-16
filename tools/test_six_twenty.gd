extends SceneTree

const Packs = preload("res://scripts/campaign_maps.gd")
const Builder = preload("res://tools/campaign_queues.gd")

func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	var packs := Packs.new()
	var builder := Builder.new()
	var tested := 0
	for n in range(6, 21):
		var level := packs.open_playable(n)
		assert(level != null, "Не готов уровень %d" % n)
		assert(Level.time_limit_for(n - 1) == 0 and Level.difficulty_of(n - 1) == 0)
		var targets := [400,400,290,400,230,400,700,700,200,400,400,400,700,380,830]
		var colors := [3,3,5,5,6,6,3,3,6,6,6,5,4,7,8]
		assert(absf(level.blocks_left() - targets[n-6]) <= targets[n-6] * 0.1)
		assert(Level.COLORS.keys().filter(func(k): return level.cells.has(k)).size() == colors[n-6])
		var unique := {}
		var counts := []
		for layout in level.campaign_layouts:
			var columns := level.attempt_columns()
			assert(not unique.has(str(columns)))
			unique[str(columns)] = true
			assert(builder.solved(level, columns, layout.proof))
			var hidden := 0
			var groups := {}
			var ammo := {}
			var count := 0
			for c in columns.size():
				var col := columns[c]
				assert(not col.is_empty() and not col[0].hide)
				count += col.size()
				for item in col:
					ammo[item.color] = ammo.get(item.color, 0) + item.ammo
					if item.hide:
						hidden += 1
						assert(not item.has("pair"))
					if item.has("pair"):
						if not groups.has(item.pair):
							groups[item.pair] = []
						groups[item.pair].append(c)
			for key in Level.COLORS:
				assert(level.cells.count(key) == ammo.get(key, 0))
			for pair in groups.values():
				assert(pair.size() == 2 and pair[1] == pair[0] + 1)
			assert(n >= 8 or hidden == 0)
			assert(n != 8 or hidden == 1)
			assert(n >= 14 or groups.is_empty())
			assert(n != 14 or groups.size() == 1)
			counts.append(count)
			tested += 1
		assert(unique.size() == 4)
		print(n, " ", level.name, " ", level.blocks_left(), " ", counts)
	assert(tested == 60 and Level.count() >= 20)
	print("PASS 60 раскладок")
	quit()
