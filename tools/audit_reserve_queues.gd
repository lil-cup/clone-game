extends SceneTree

const Draft = preload("res://tools/reserve_queues.gd")
const Benchmark = preload("res://tools/measure_players.gd")
var builder := Draft.new()
var sim := Benchmark.Sim.new()
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var first := 1 if args.is_empty() else int(args[0])
	var last := 80 if args.size() < 2 else int(args[1])
	print("level,variant,tier,columns,pandas,min_depth,max_depth,hidden,min_ammo,max_ammo,attempt,proof,random,beginner,experienced,planner,index,target,formation")
	for n in range(first,last+1):
		var plan := builder.stage(n)
		var board := builder.board_for(plan)
		var layouts := builder.build(board,plan)
		assert(layouts.size() == plan.layouts)
		for i in layouts.size():
			measure(board,plan,i,layouts[i])
	quit()


func measure(board: Level, plan: Dictionary, i: int, entry: Dictionary) -> void:
	var columns: Array[Array] = entry.columns
	var formation := []
	var depths := []
	var charges := []
	var hidden := 0
	for col in columns:
		depths.append(col.size())
		var line := []
		for panda in col:
			charges.append(panda.ammo)
			hidden += int(panda.hide)
			var tag := "@%d" % panda.pair if panda.has("pair") else ""
			line.append(("?" if panda.hide else "") + panda.color + str(panda.ammo) + tag)
		formation.append(" ".join(line))
	var wins := []
	for mode in Benchmark.ORDER:
		var won := 0
		for seed_value in Benchmark.SEEDS:
			rng.seed = seed_value
			won += int(sim.play(board,columns,mode,rng))
		wins.append(won)
	var index: float = 100.0*(1.0-(wins[0]+2.0*wins[1])/(3*Benchmark.SEEDS.size()))
	print("%d,%d,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.4f,%.2f,%s" % [
		plan.level,i+1,plan.tier,columns.size(),charges.size(),depths.min(),depths.max(),
		hidden,charges.min(),charges.max(),entry.attempt,entry.proof,
		wins[0],wins[1],wins[2],wins[3],index,plan.index," | ".join(formation)])
