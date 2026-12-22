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
	var sim := preload("res://tools/queue_simulation.gd").new()
	var first: Dictionary = Model.actions(sim,board,cols,[],5)[0]
	var route := Model.route_value(sim,board,cols,[],first,0)
	assert(is_equal_approx(route, -4.0 + 8.0 * 0.8 + 0.64 + 5.0))
	assert(Model.route_value(sim,board,cols,[],first,5) == -INF)
	assert(board.blocks_left() == 9 and cols[0].size() == 1 and red.ammo == 8)
	var secret := red.duplicate()
	secret.hidden = true
	assert(Model.route_value(sim,board,[[blue,secret]],[],first,0) == -4)
	# Нужная пара за одной преградой в соседней колонке.
	var a := red.duplicate()
	var b := blue.duplicate()
	a.merge({"pair":1,"group_size":2,"link_order":0})
	b.merge({"pair":1,"group_size":2,"link_order":1})
	assert(Model.depths([[a],[blue,b]],{"R":8}) == [1,1])
	assert(Model.depths([[a],[]],{"R":8}) == [4])
	assert(Model.depths([[a],[b]],{"R":8}) == [0,0])
	var locked := b.duplicate()
	locked.lock = "K"
	assert(Model.depths([[a],[locked]],{"R":8}) == [4,4])
	var pipe := red.duplicate()
	pipe.pipe = true
	assert(Model.depths([[blue,pipe]],{"R":8}) == [4])
	assert(Model.depths([[pipe]],{"R":8}) == [0])
	# Неполная связка не влезает на ленту. Пустой участник
	# остаётся в связке до последнего выстрела напарника.
	assert(Model.actions(sim,board,[[a],[b]],[],1).is_empty())
	var pair: Dictionary = Model.actions(sim,board,[[a],[b]],[],2)[0]
	b.ammo = 15
	assert(Model.route_value(sim,board,[[a],[b]],[],pair,4) == -INF)
	assert(Model.route_value(sim,board,[[a],[b]],[],pair,3) > -INF)
	assert(a.ammo == 8 and b.ammo == 15 and board.blocks_left() == 9)
	a.ammo = 0
	assert(not Model.useful(a,{"R":8}))
	assert(Model.actions(sim,board,[],[[a,b]],1).is_empty())
	assert(Model.actions(sim,board,[],[[a,b]],2).size() == 2)
	var row := {"frames": 60, "peak": 4, "left": 2, "ammo": 10,
		"metrics": {"G": 0.0, "C": 0.0, "V": 0.0, "S": 0.0}}
	var summary := Model.summarize([row], 1, 40, 6, 60)
	assert(summary.parts.P == 20 and summary.parts.A == 20 and summary.parts.H == 70)
	assert(is_equal_approx(summary.raw, 0.9 * (17.5 + 2.0 + 2.0) + 1.0))
	print("PASS difficulty")
	quit()
