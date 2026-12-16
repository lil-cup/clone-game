extends SceneTree

const Packs = preload("res://scripts/campaign_maps.gd")

func _init() -> void:
	var packs := Packs.new(func(_first): return {1: {"name": "Свет", "map": ["YYYYY"]}})
	var level := packs.open(1)
	var board := Board.new()
	board.build_level(level, 10.0)
	assert(board.get_child_count() == 1)
	var batch: MultiMeshInstance3D = board.get_child(0)
	assert(batch.multimesh.use_colors and batch.material_override.vertex_color_use_as_albedo)
	assert(level.simulate_lap("R", 5) == 0)
	assert(level.simulate_lap("Y", 5) == 5)
	board.free()
	for key in Level.COLORS:
		check_patch(key)
	var first_board := Board.new()
	first_board.build_level(Packs.new().open_playable(1), 10.0)
	assert(first_board.get_child(0).multimesh.use_colors)
	var batch_before := first_board.get_child(0)
	assert(batch_before.material_override.vertex_color_use_as_albedo)
	first_board.toggle_shading()
	assert(not batch_before.material_override.vertex_color_use_as_albedo)
	first_board.toggle_shading()
	assert(batch_before.material_override.vertex_color_use_as_albedo)
	first_board.free()
	print("PASS оттенки и попадания")
	quit()


func check_patch(key: String) -> void:
	var rows := []
	for i in 9:
		rows.append(key.repeat(9))
	var patch := Level.new()
	patch.fill_map(rows)
	patch.shaded_blocks = true
	var board := Board.new()
	board.build_level(patch, 10.0)
	var tones := {}
	for cell in board.blocks:
		tones[board.block_tint(cell, key).to_html()] = true
	assert(tones.size() == (3 if key == "W" else 5))
	assert(board.block_tint(Vector2i(4, 4), key) == Level.COLORS[key])
	assert(board.block_tint(Vector2i.ZERO, key).v > board.block_tint(Vector2i(8, 8), key).v)
	assert(board.get_child_count() == 1)
	board.free()
