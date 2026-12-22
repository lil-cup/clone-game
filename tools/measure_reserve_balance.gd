extends "res://tools/measure_strategies.gd"

const Reserve = preload("res://tools/reserve_balance.gd")
# Номера вариантов из docs/reserve-120.csv. Все очереди собираются в памяти.
const PICKS := [[-1,19,7,30],[13,16,8,12],[13,7,8,7],[-1,-1,14,5],[8,7,8,14]]
var generator := Reserve.new()


func previous() -> Level:
	var board := stage_six()
	var prior := []
	for slot in 4:
		var step: int = PICKS[id][slot]
		var key: int = goal.level*10000 + slot*100 + step
		var entry: Dictionary = board.campaign_layouts[slot]
		if step >= Reserve.CANDIDATES:
			entry = Reserve.cluster(board,entry,key)
		elif step >= 0:
			entry = Reserve.arrange_chain(board,entry,key)
		assert(tuner.validate(board,goal,entry,prior))
		prior.append(entry)
		board.campaign_layouts[slot] = entry
	return board


func evaluate_scene(board: Level, entry: Dictionary, slot: int) -> Dictionary:
	var original: Dictionary = board.campaign_layouts[slot]
	board.campaign_layouts[slot] = entry
	var plans := []
	for interval in INTERVALS:
		var result := await match_scene(board,slot,"plan",700,interval)
		plans.append(result)
		if result.outcome != "clear":
			break
	var blind := []
	if plans.size() == INTERVALS.size() and plans.back().outcome == "clear":
		for trial in range(700,708):
			blind.append(await match_scene(board,slot,"reserve5",trial,Spam.TAP_FRAMES))
	board.campaign_layouts[slot] = original
	return Reserve.score_scene(goal,plans,blind)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].is_valid_int() or int(args[0]) not in range(5) or args[1] not in ["before","tune"]:
		push_error("Укажите испытание 0–4 и режим before или tune")
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	var board := stage_six()
	if args[1] == "tune":
		for slot in 4:
			var pick := await generator.refine(board,goal,slot,evaluate_scene)
			board.campaign_layouts[slot] = pick.entry
			pick.erase("entry")
			print("pick ",slot," ",JSON.stringify(pick))
	for slot in 4:
		for mode in ["reserve5","plan"]:
			for i in (REPEATS if mode == "reserve5" else TEMPOS.size()):
				var interval: int = Spam.TAP_FRAMES if mode == "reserve5" else TEMPOS[i]
				var result := await match_scene(board,slot,mode,FIRST_SEED+i,interval)
				print("run ",JSON.stringify(result))
	assert(Trials.CARDS == original and board.destroyed == 0)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",id)
	quit()
