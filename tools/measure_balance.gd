extends "res://tools/measure_path_queues.gd"

const Samples = preload("res://tools/trial_paths.gd")
# Номера путей из журнала этапа 5. Игровые очереди и рисунки не сохраняем.
const PATHS := [[0,12,17,25],[0,16,17,23],[9,14,21,22],[19,39,40,60],[0,5,6,12]]
const Balance = preload("res://tools/queue_balance.gd")
var tuner := Balance.new()
var goal: Dictionary
var samples := Samples.new()
var id := 0
var frames := 0


func baseline() -> Level:
	var board := Trials.make_level(id)
	var plan := samples.plan_for(id)
	var entries := []
	for attempt in PATHS[id]:
		var entry := samples.builder.next_layout(board,plan,entries,attempt)
		assert(not entry.is_empty() and entry.attempt == attempt)
		entries.append(entry)
	board.campaign_layouts = entries
	return board


func observe(_board: Level, frame: int, _starts: int) -> void:
	if frame == 0:
		enable_timer(current_scene as Game,id)
	frames = frame


func smart(board: Level, entry: Dictionary, interval: int) -> Dictionary:
	prepare_copy(board,entry)
	var result := await measure(Trials.STAGE,0,interval,observe)
	var game := current_scene as Game
	var outcome := "clear"
	if result.is_empty():
		outcome = "limit"
		if game.finished:
			outcome = "timeout" if game.time_label and game.time_left <= 0 else "overflow"
		frames += 1
		await process_frame
		await process_frame
	return {"outcome":outcome,"frames":frames,"interval":interval,"left":game.level.blocks_left(),
		"launches":launches,"raw":result.get("raw",null),"parts":result.get("parts",{})}


func control(board: Level, tag: String) -> void:
	for i in board.campaign_layouts.size():
		var entry: Dictionary = board.campaign_layouts[i]
		var wins := 0
		var results := []
		for interval in INTERVALS:
			results.append(await smart(board,entry,interval))
		print("smart ",tag," ",i," ",JSON.stringify(results))
		for t in range(100,120):
			var result := await play(board,id,i,"reserve",t,Spam.TAP_FRAMES)
			wins += int(result[0] == "clear")
			print("reserve ",tag," ",i," ",t," ",JSON.stringify(result))
		print("total ",tag," ",i," ",wins)


func evaluate(board: Level, entry: Dictionary, slot: int) -> Dictionary:
	var runs := []
	for interval in [24,33,37]:
		var record := await smart(board,entry,interval)
		runs.append(record)
	var spam := []
	for trial in range(30,34):
		var result := await play(board,id,slot,"reserve",trial,Spam.TAP_FRAMES,entry)
		spam.append(result[0])
	return Balance.metrics(goal,runs,spam,Trials.CARDS[id].seconds)


# Перепроверяем лидеров на других темпах и стартах. В итоговый контроль
# ни один из этих запусков не входит.
func verify_balance(board: Level, entry: Dictionary, slot: int) -> Dictionary:
	var runs := []
	for interval in [22,27,32,35,38]:
		runs.append(await smart(board,entry,interval))
	var spam := []
	for trial in range(40,45):
		var result := await play(board,id,slot,"reserve",trial,Spam.TAP_FRAMES,entry)
		spam.append(result[0])
	return Balance.metrics(goal,runs,spam,Trials.CARDS[id].seconds)


func optimize(board: Level) -> Level:
	var batches := []
	for i in 4:
		var result := await tuner.tune(board,goal,i,evaluate)
		board.campaign_layouts[i] = result.entry
		batches.append(result.choices)
		result.erase("choices")
		result.erase("entry")
		print("report ",i," ",JSON.stringify(result))
	var scores := []
	for i in 4:
		var selected := await tuner.select(board,goal,i,batches[i],verify_balance)
		board.campaign_layouts[i] = selected.entry
		scores.append(selected.score)
		selected.erase("entry")
		print("selected ",i," ",JSON.stringify(selected))
	var regions := await tuner.tune_regions(board,goal,Samples.Templates.trial(id),scores,verify_balance)
	board = regions.board
	regions.erase("board")
	print("regions ",JSON.stringify(regions))
	return board


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].is_valid_int() or int(args[0]) not in range(5) or args[1] not in ["before","tune"]:
		push_error("Укажите испытание 0–4 и режим before или tune")
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	var board := baseline()
	goal = Goals.profile(samples.plan_for(id))
	if args[1] == "before":
		await control(board,"before")
	else:
		board = await optimize(board)
		await control(board,"after")
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",id)
	quit()
