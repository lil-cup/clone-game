extends SceneTree

const Sim = preload("res://tools/queue_simulation.gd")
const ORDER := [Sim.RANDOM, Sim.BEGINNER, Sim.EXPERIENCED, Sim.PLANNER]
const LABELS := ["random", "beginner", "planner", "experienced"]
const SEEDS := [41017, 51031, 61043, 71059, 81071, 91081, 101093, 111103]
const CHECK_SEEDS := [210011, 220021, 230033, 240041, 250049, 260057, 270061, 280073]
const HOLDOUT_SEEDS := [310019, 320027, 330037, 340043, 350051, 360059, 370061, 380069]
var sim := Sim.new()
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var start := 1 if args.is_empty() else int(args[0])
	var end := Level.count() if args.size() < 2 else int(args[1])
	var packs := preload("res://scripts/campaign_maps.gd").new()
	for n in range(start, end + 1):
		var board := packs.open_playable(n)
		if board == null:
			push_error("Нет раскладок %d" % n)
			quit(1)
			return
		for i in board.campaign_layouts.size():
			measure(board, i)
	quit()


func measure(board: Level, i: int) -> void:
	var entry: Dictionary = board.campaign_layouts[i]
	var cols: Array[Array] = []
	cols.assign(entry.columns)
	# Контрольная серия повторяет порядок вызовов RNG при генерации.
	for mode in [Sim.RANDOM, Sim.BEGINNER, Sim.PLANNER]:
		rng.seed = int(entry.proof) if mode == Sim.PLANNER else 781
		for trial in (1 if mode == Sim.PLANNER else 4):
			record(board, cols, i, mode, trial + 1, "control")
	var args := OS.get_cmdline_user_args()
	var seeds := CHECK_SEEDS if args.has("check") else SEEDS
	if args.has("holdout"):
		seeds = HOLDOUT_SEEDS
	for mode in ORDER:
		for value in seeds:
			rng.seed = value
			record(board, cols, i, mode, value, "sample")


func record(board: Level, cols: Array[Array], i: int, mode: int, trial: int, series: String) -> void:
	var won := sim.play(board, cols, mode, rng)
	print(series, ",", board.index + 1, ",", i + 1, ",", LABELS[mode], ",", trial, ",", int(won), ",", sim.launches, ",", sim.peak, ",", sim.empty_launches, ",", sim.reason)
