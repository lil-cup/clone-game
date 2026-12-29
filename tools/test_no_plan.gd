extends SceneTree

const Strategies = preload("res://tools/measure_strategies.gd")


func _initialize() -> void:
	var board := Level.new()
	board.fill_map(["RRR", "RBR", "RRR"])
	assert(Strategies.seen_colors(board, false).has("B"))
	assert(not Strategies.seen_colors(board, true).has("B"))
	board.hidden_blocks[Vector2i.ONE] = true
	assert(not Strategies.seen_colors(board, false).has("B"))
	board.hidden_blocks.clear()
	board.cells[1] = ""
	assert(Strategies.seen_colors(board, true).has("B"))
	board.ice[Vector2i.ONE] = 2
	assert(not Strategies.seen_colors(board, true).has("B"))
	assert(not Strategies.seen_colors(board, false).has("B"))
	board.ice.clear()
	board.glacier = Rect2i(1, 1, 1, 1)
	assert(not Strategies.seen_colors(board, false).has("B"))
	board.barrier_keys.assign(["G", "", "", ""])
	board.barrier_lengths.assign([1, 0, 0, 0])
	assert(Strategies.seen_colors(board, false).has("G"))
	board.barrier_lengths[0] = 0
	assert(not Strategies.seen_colors(board, false).has("G"))

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var choices: Array[Shooter] = []
	for color in ["G", "B", "R"]:
		var panda := Shooter.new()
		panda.color = color
		choices.append(panda)
	var colors := {"B": true, "R": true}
	assert(Strategies.visible_pick(choices, colors, true, rng) == choices[1])
	choices[1].hidden = true
	assert(Strategies.visible_pick(choices, colors, true, rng) == choices[2])
	assert(Strategies.visible_pick(choices, colors, false, rng) == choices[2])
	assert(Strategies.visible_pick(choices, {}, true, rng) == choices[0])
	choices[1].hidden = false
	var seen := {}
	for i in 32:
		var s := Strategies.visible_pick(choices, colors, false, rng)
		seen[s.color] = true
	assert(seen.size() == 2 and not seen.has("G"))
	for panda in choices:
		panda.free()
	print("PASS no plan")
	quit()
