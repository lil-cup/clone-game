extends SceneTree

const Players = preload("res://tools/measure_players.gd")
const Sim = preload("res://tools/queue_simulation.gd")

# В режиме devices берём 32 старта для настройки, иначе 40. Последние 8 независимы.
func _initialize() -> void:
	var packs := preload("res://scripts/campaign_maps.gd").new()
	var args := OS.get_cmdline_user_args()
	var first := int(args[0]) if args.size() else 1
	var last := int(args[1]) if args.size() > 1 else Level.count()
	var rng := RandomNumberGenerator.new()
	var sim := Sim.new()
	var devices := args.has("devices")
	var seeds := Players.SEEDS + Players.HOLDOUT_SEEDS + Players.CHECK_SEEDS
	if not devices:
		for i in 16:
			seeds.append(987651 + i * 7919)
	for i in 8:
		seeds.append(4202031 + i * 3011)
	if devices:
		for i in 8:
			seeds.append(7917521 + i * 1823)
	for n in range(first, last + 1):
		var board := packs.open_playable(n)
		assert(board != null)
		if devices:
			if board.gates.is_empty() and board.generators.is_empty() and board.egg_cells.is_empty() and board.ice.is_empty():
				continue
		elif board.keys.is_empty() and (board.covers.is_empty() or not board.egg_cells.is_empty()):
			continue
		for i in board.campaign_layouts.size():
			var cols: Array[Array] = []
			cols.assign(board.campaign_layouts[i].columns)
			for mode in [Sim.RANDOM, Sim.BEGINNER]:
				for j in seeds.size():
					rng.seed = seeds[j]
					var win := sim.play(board, cols, mode, rng)
					print("balance,", n, ",", i + 1, ",", 1 if mode == Sim.RANDOM else 2, ",", j, ",", int(win))
	quit()
