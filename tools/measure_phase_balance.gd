extends "res://tools/measure_joint_balance.gd"

const Phases = preload("res://tools/phase_balance.gd")

# Три независимые ветки от обычной партии. Повторяем тот же префикс,
# заменяем один полезный запуск и дальше снова играем с планированием.
var fork := {}
var windows := []
var shots := []
var ticks := 0
var bad: Shooter
var parked_wrong := false


func decide(game: Game, occupied: int, mode: String, branch: int) -> void:
	ticks += 1
	if is_instance_valid(bad) and bad.slot >= 0:
		parked_wrong = true
	for event in shots:
		if ticks-event.tick <= 8:
			event.peak = maxi(event.peak,occupied)
	var riding := game.on_belt_count()
	if riding >= 3 or game.endgame() or occupied == Level.SLOTS:
		super.decide(game,occupied,mode,branch)
		return
	var targets := sim.visible_counts(game.level)
	var wrong: Shooter
	for col in game.columns:
		if col and not targets.has(col[0].color) and Spam.can_launch(game,col[0],game.belt_limit-riding):
			wrong = col[0]
			break
	if not fork.is_empty() and launches == fork.move and ticks == fork.tick:
		assert(wrong != null and wrong.column == fork.column and wrong.color == fork.wrong)
		bad = wrong
		shots.append({"tick":ticks,"peak":occupied})
		game.send_to_belt(wrong)
		return
	super.decide(game,occupied,mode,branch)
	if not fork.is_empty() or not wrong or game.on_belt_count() == riding:
		return
	var chosen := game.pending.back() as Shooter
	if not targets.has(chosen.color):
		return
	var phase := mini(2,3*game.level.destroyed/(game.level.destroyed+game.blocks_remaining))
	windows[phase] += 1
	if shots.any(func(s): return s.phase == phase):
		return
	shots.append({"phase":phase,"tick":ticks,"move":launches,"peak":occupied,
		"column":wrong.column,"wrong":wrong.color,"good":chosen.color,"occupied":occupied})


func planned(board: Level, slot: int, trial: int, interval: int, error := {}) -> Dictionary:
	ticks = 0
	fork = error
	bad = null
	parked_wrong = false
	windows = [0,0,0]
	shots = []
	var result := await match_scene(board,slot,"plan",trial,interval)
	if error.is_empty():
		result.windows = windows
		result.choices = shots
	else:
		assert(shots.size() == 1)
		result.mode = "mistake"
		result.phase = error.phase
		result.parked_wrong = parked_wrong
		result.extra = shots[0].peak-error.peak
	return result


func control_phases(board: Level, slots := [0,1,2,3]) -> void:
	for slot: int in slots:
		for i in TEMPOS.size():
			var result := await planned(board,slot,FIRST_SEED+i,TEMPOS[i])
			print("run ",JSON.stringify(result))
			if TEMPOS[i] == 25:
				for event in result.choices:
					var attempt := await planned(board,slot,FIRST_SEED+i,TEMPOS[i],event)
					print("run ",JSON.stringify(attempt))
		for i in REPEATS:
			var spam := await match_scene(board,slot,"reserve5",FIRST_SEED+i,Spam.TAP_FRAMES)
			print("run ",JSON.stringify(spam))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].is_valid_int() or int(args[0]) not in range(5) or args[1] not in ["before","tune"]:
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	var board := selected(previous())
	var cells := board.cells.duplicate()
	if args[1] == "tune":
		await refine_phases(board)
	await control_phases(board)
	assert(Trials.CARDS == original and board.destroyed == 0 and board.cells == cells)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",id)
	quit()


func evaluate_phases(board: Level, slot: int, sample: Dictionary, base: Dictionary) -> Dictionary:
	var plans := []
	var errors := []
	var blind := []
	for interval in [30,21,39]:
		var result := await planned(board,slot,1700,interval)
		plans.append(result)
		if result.outcome != "clear":
			break
	if plans.back().outcome == "clear":
		for event in plans[0].choices:
			errors.append(await planned(board,slot,1700,30,event))
	var preview := Phases.grade(goal,sample,plans,errors,blind)
	if base.is_empty() or (not preview.failed and preview.losses == 0
			and preview.pressure >= base.pressure and preview.coverage >= base.coverage):
		for trial in range(1700,1708):
			var result := await match_scene(board,slot,"reserve5",trial,Spam.TAP_FRAMES)
			blind.append(result.outcome)
	return Phases.grade(goal,sample,plans,errors,blind)


func refine_phases(board: Level) -> void:
	var gen := Phases.new()
	var original := board.campaign_layouts.duplicate()
	var picks := []
	for slot in 4:
		var pick := await gen.refine_slot(board,samples.plan_for(id),goal,slot,evaluate_phases)
		board.campaign_layouts[slot] = pick.entry
		picks.append(pick)
	var templates := board.campaign_layouts.duplicate()
	for slot in 4:
		var pick := await gen.retry_slot(board,goal,slot,templates,picks[slot],evaluate_phases)
		board.campaign_layouts[slot] = pick.entry
		picks[slot] = pick
	await verify_picks(board,original,picks)


# Темпы не совпадают с подбором и итоговым сравнением. При срыве
# возвращаем только соответствующую исходную очередь.
func verify_picks(board: Level, original: Array, picks: Array) -> void:
	for slot in 4:
		var pick: Dictionary = picks[slot]
		pick.proposed = pick.step
		pick.verified = []
		if pick.step >= 0:
			for interval in [22,24,26,28,32,34,36,38]:
				var result := await planned(board,slot,1950,interval)
				pick.verified.append([interval,result.outcome])
				if result.outcome != "clear":
					board.campaign_layouts[slot] = original[slot]
					pick.step = -1
					pick.score = pick.log[0].score
					pick.in_band = Phases.deviation(goal,pick.score.rate) == 0 and not pick.score.failed
					break
		var others := board.campaign_layouts.duplicate()
		var current: Dictionary = others.pop_at(slot)
		assert(tuner.validate(board,goal,current,others))
		pick.erase("entry")
		print("pick ",JSON.stringify(pick))
