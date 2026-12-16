extends SceneTree

const Draft = preload("res://tools/reserve_queues.gd")


func _initialize() -> void:
	var builder := Draft.new()
	var widths := [0,0,0]
	var total := 0
	for n in range(1,81):
		var stage := builder.stage(n)
		var board := builder.board_for(stage)
		var expected: Dictionary = Draft.Gallery.Art.measure(Draft.Gallery.card(n).map).counts
		var layouts := builder.build(board,stage)
		assert(layouts.size() == (1 if n <= 3 else 4), str(n))
		widths[board.column_count-3] += 1
		var seen := {}
		for entry in layouts:
			var columns: Array[Array] = entry.columns
			assert(columns.size() == stage.columns)
			var order := []
			var totals := {}
			var heights := []
			var hidden := 0
			var count := 0
			for col in columns:
				heights.append(col.size())
				assert(not col.is_empty() and not col[0].hide)
				order.append(col.map(func(p): return p.color))
				for i in col.size():
					var panda: Dictionary = col[i]
					assert(panda.color in Level.COLORS and panda.ammo >= Level.MIN_AMMO)
					assert(not panda.has("pair"))
					if panda.hide:
						assert(n >= 8 and n != 41)
						assert(n != 8 or i == 1)
						assert(n != 65 or i >= 2)
						hidden += 1
					totals[panda.color] = totals.get(panda.color,0) + panda.ammo
					count += 1
			assert(not seen.has(str(order)))
			seen[str(order)] = true
			assert(heights.max()-heights.min() <= 1)
			assert(totals == expected)
			assert(count >= (6 if n <= 20 else (15 if n <= 50 else 20)))
			assert(count <= (34 if n <= 20 else (42 if n <= 50 else 55)))
			assert(n != 8 or hidden == 1)
			assert(n < 8 or n == 41 or hidden > 0)
			assert(stage.tier != "T" or hidden <= 3)
			assert(n != 65 or columns.any(func(c): return c[0].color != c[1].color))
			assert(n != 65 or heights.min() >= 7)
			assert(builder.solved(board,columns,entry.proof))
			if n <= 3:
				var rotated := columns.duplicate()
				for step in columns.size()-1:
					rotated.push_back(rotated.pop_front())
					assert(builder.solved(board,rotated,entry.proof))
			total += 1
	assert(total == 311 and widths == [26,35,19])
	print("PASS ",total," layouts, widths ",widths)
	quit()
