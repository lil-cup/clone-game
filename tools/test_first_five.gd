extends SceneTree

const Packs = preload("res://scripts/campaign_maps.gd")
const Builder = preload("res://tools/campaign_queues.gd")

func _initialize() -> void:
	var packs := Packs.new()
	var builder := Builder.new()
	var total := 0
	for n in range(1, 6):
		var level := packs.open_playable(n)
		assert(level != null, "Нет готового уровня %d" % n)
		assert(level.blocks_left() >= 180 and level.blocks_left() <= 450)
		var colors := {}
		for key in level.cells:
			if key != "":
				colors[key] = true
		assert(colors.size() == [3, 4, 3, 4, 4][n - 1])
		assert(level.cells == gallery_board(n).cells)
		var counts := []
		for entry in level.campaign_layouts:
			var columns: Array[Array] = []
			columns.assign(entry.columns)
			var count := 0
			for col in columns:
				count += col.size()
				var sim := packs.open(n)
				var first: Dictionary = col.front()
				var hits := sim.simulate_lap(first.color, first.ammo)
				if n <= 3:
					print("Старт ", n, " ", first.color, " ", hits, "/", first.ammo)
					assert(hits > 0)
			counts.append(count)
			assert(count >= 6 and count <= 16)
			assert(builder.solved(level, columns, entry.proof))
			total += 1
		print(n, " ", level.name, " ", level.blocks_left(), " ", colors.size(), " ", counts)
	assert(total == 11)
	print("PASS первые пять")
	quit()


func gallery_board(n: int) -> Level:
	var board := Level.new()
	board.fill_map(preload("res://tools/gallery.gd").card(n).map)
	return board
