extends SceneTree

const Model = preload("res://tools/difficulty_model.gd")


func _initialize() -> void:
	quit(1)
	check()


func check() -> void:
	assert(Model.normalize(20, 20, 35) == 30)
	assert(Model.normalize(35, 20, 35) == 70)
	assert(Model.normalize(0, 20, 35) == 0)
	assert(Model.normalize(100, 20, 35) == 100)
	assert(Model.tier(14.99) == "Обучающий" and Model.tier(15) == "Обычный")
	assert(Model.tier(40) == "Средний" and Model.tier(60) == "Сложный")
	assert(Model.tier(80) == "Очень сложный")
	assert(Model.depth_score([25, 55, 55, 100], false) == 43)
	assert(Model.depth_score([25], false) == 25)
	assert(Model.depth_score([25], true) == 10)
	assert(Model.choice_score([10, 8, 7, -INF]) == 50)
	assert(Model.choice_score([0, -INF]) == 100)
	assert(is_equal_approx(Model.weighted({"H": 100, "G": 100, "C": 100, "V": 100,
		"P": 100, "A": 100, "S": 100}), 100))

	var board := Level.new()
	board.fill_map(["RRR", "RBR", "RRR"])
	board.cache_lane_fronts()
	assert(Model.color_score(board, {"R": 8}) == 50)
	var red := {"color": "R", "ammo": 8, "hidden": false, "lock": ""}
	var blue := {"color": "B", "ammo": 1, "hidden": false, "lock": ""}
	var cols := [[blue], [red]]
	# Первый ход не стреляет, второй открывает центр, третий забирает синюю из запаса.
	var route := Model.route_value(board, cols, [], 0, 0)
	assert(is_equal_approx(route, -4.0 + 8.0 * 0.8 + 0.64 + 5.0))
	assert(Model.route_value(board, cols, [], 0, 5) == -INF)
	assert(board.blocks_left() == 9 and cols[0].size() == 1 and red.ammo == 8)
	var secret := red.duplicate()
	secret.hidden = true
	assert(Model.route_value(board, [[blue, secret]], [], 0, 0) == -4)
	var row := {"frames": 60, "peak": 4, "left": 2, "ammo": 10,
		"metrics": {"G": 0.0, "C": 0.0, "V": 0.0, "S": 0.0}}
	var summary := Model.summarize([row], 1, 40, 6, 60)
	assert(summary.parts.P == 20 and summary.parts.A == 20 and summary.parts.H == 70)
	assert(is_equal_approx(summary.raw, 0.9 * (17.5 + 2.0 + 2.0) + 1.0))
	print("PASS difficulty")
	quit()
