extends SceneTree

const Sim = preload("res://tools/queue_simulation.gd")

func _initialize() -> void:
	var sim := Sim.new()
	var rng := RandomNumberGenerator.new()
	var board := Level.new()
	board.fill_map(["R"])
	var queue: Array[Array] = [[{"color":"R","ammo":1,"hide":false}]]
	assert(sim.play(board, queue, Sim.EXPERIENCED, rng))
	assert(sim.launches == 1 and sim.peak == 0 and sim.empty_launches == 0)
	assert(queue[0][0].ammo == 1 and board.blocks_left() == 1)
	queue[0][0].color = "B"
	assert(not sim.play(board, queue, Sim.EXPERIENCED, rng))
	assert(sim.peak == 1 and sim.empty_launches == sim.launches and sim.reason == "stalled")
	assert(sim.experienced_score(10, 2, 2, false, 4, 0) < sim.experienced_score(1, 0, 1, true, 4, 0))
	board.fill_map(["RRR","RRR","RRR"])
	var edge := sim.visible_counts(board)
	assert(edge.R == 8)
	assert(sim.visible_hits([{"color":"R","ammo":6},{"color":"R","ammo":7}], edge) == 8)
	board.fill_map(["R"])
	var action := {"group":queue[0].duplicate(true), "slot":-1, "columns":[0]}
	queue[0].append({"color":"R","ammo":1,"hide":true})
	var score := sim.move_score(board, queue, action, Sim.EXPERIENCED, 0, sim.visible_counts(board))
	queue[0][1].color = "B"
	assert(score == sim.move_score(board, queue, action, Sim.EXPERIENCED, 0, sim.visible_counts(board)))
	queue[0].clear()
	for i in 6:
		queue[0].append({"color":"B","ammo":1,"hide":false})
	assert(not sim.play(board, queue, Sim.EXPERIENCED, rng))
	assert(sim.peak == 6 and sim.reason == "overflow")
	print("PASS метрики, скрытые цвета, резерв, независимость попыток")
	quit()
