extends "res://tools/measure_phase_balance.gd"

# Зафиксированные варианты этапа 7 из docs/phases-120.csv.
# Для Лисы перестановка 112 построена из кандидата 22 второй очереди
# до отката этой очереди. Сам кандидат в игру не попадает.
const FINAL := [[-1,9,120,23],[-1,-1,-1,18],[-1,-1,112,-1],[7,110,19,-1],[-1,-1,-1,-1]]


func reference() -> Level:
	var board := selected(previous())
	var templates := board.campaign_layouts.duplicate()
	var gen := Phases.new()
	for slot in 4:
		var step: int = FINAL[id][slot]
		if step < 0:
			continue
		if step < 100:
			board.campaign_layouts[slot] = gen.weave(board,samples.plan_for(id),goal,slot,step)
		else:
			var lane := (step-100)/10
			var source: Dictionary = templates[lane]
			if id == 2:
				source = gen.weave(board,samples.plan_for(id),goal,lane,22)
			board.campaign_layouts[slot] = gen.rearrange(source,goal.level*10000+slot*1000+step)
	for slot in 4:
		var others := board.campaign_layouts.duplicate()
		var entry: Dictionary = others.pop_at(slot)
		assert(tuner.validate(board,goal,entry,others))
	return board


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1,2] or (args.size() == 2 and args[1] != "model") or not args[0].is_valid_int() or int(args[0]) not in range(5):
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	var board := reference()
	var cells := board.cells.duplicate()
	if args.size() == 1:
		await control_phases(board)
	else:
		for slot in 4:
			for i in TEMPOS.size():
				var game := await start_match(board,id,slot,FIRST_SEED+i)
				var result := await measure_loaded(game,Trials.STAGE,TEMPOS[i])
				if result.is_empty():
					push_error("Не подтверждён замер %d/%d/%d" % [id,slot,TEMPOS[i]])
					quit(1)
					return
				result.merge({"id":id,"layout":slot+1,"interval":TEMPOS[i]})
				print("verified ",JSON.stringify(result))
	assert(Trials.CARDS == original and board.destroyed == 0 and board.cells == cells)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",id)
	quit()
