extends "res://tools/measure_balance.gd"

# Индексы и причины принятых правок из журнала этапа 6. Восстанавливаем
# окончательный выбор после перепроверки, не повторяя подбор на новых стартах.
const STEPS := [
	[[[2,"easy"],[7,"easy"],[9,"reserve"],[11,"choice"]],[[1,"easy"],[7,"easy"],[11,"reserve"]],[[1,"reserve"],[6,"easy"]],[]],
	[[],[[1,"reserve"]],[],[[0,"easy"],[1,"easy"],[2,"reserve"],[10,"reserve"],[11,"reserve"]]],
	[[],[[1,"reserve"]],[],[[0,"reserve"],[2,"reserve"],[3,"reserve"],[6,"reserve"],[8,"reserve"],[9,"reserve"]]],
	[[[0,"reserve"],[10,"reserve"]],[],[[4,"easy"]],[]],
	[[[6,"timer"],[7,"timer"]],[[0,"timer"],[1,"timer"],[5,"timer"]],[[1,"timer"],[2,"timer"],[3,"timer"],[7,"timer"]],[[3,"easy"],[4,"timer"],[7,"timer"],[11,"easy"]]],
]
const TEMPOS := [20,23,25,31,40]
const FIRST_SEED := 500
const REPEATS := 20
const MAX_BRANCHES := 6
const THRESHOLD := {"reserve2":2,"reserve":3,"reserve4":4,"reserve5":5,"slow5":5,"break":3,"break5":5,"replay":3}
const MODES := ["spam","reserve2","reserve","reserve4","reserve5","slow5","break","color","careful","plan","replay","old_plan"]
var alternatives := []


func stage_six() -> Level:
	var board := baseline()
	goal = Goals.profile(samples.plan_for(id))
	var seen := []
	for i in 4:
		var entry: Dictionary = board.campaign_layouts[i]
		for step in STEPS[id][i]:
			var change := Balance.propose(board,entry.columns,entry.depth,step[1],step[0])
			assert(not change.is_empty())
		assert(tuner.validate(board,goal,entry,seen))
		seen.append(entry)
	return board


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or not args[0].is_valid_int() or int(args[0]) not in range(5) or not Array(args.slice(1)).all(func(m): return m in MODES):
		push_error("Укажите испытание 0–4 и стратегии из " + str(MODES))
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	var board := stage_six()
	for mode in args.slice(1):
		for layout in 4:
			var repeats := TEMPOS.size() if mode in ["plan","careful","old_plan"] else REPEATS
			for i in repeats:
				var interval: int = TEMPOS[i%TEMPOS.size()] if mode in ["plan","careful","color"] else Spam.TAP_FRAMES
				var trial := FIRST_SEED+i
				if mode == "slow5":
					interval = 30
				if mode == "old_plan":
					interval = INTERVALS[i]
				if mode == "replay":
					trial = 100+i
				var result := await match_scene(board,layout,mode,trial,interval)
				print("run ",JSON.stringify(result))
				if mode == "plan":
					var solved := await search(board,layout,result)
					print("run ",JSON.stringify(solved))
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",id)
	quit()


func match_scene(board: Level, layout: int, mode: String, trial: int, interval: int, branch := -1) -> Dictionary:
	var game := await start_match(board,id,layout,trial)
	var frame := 0
	var last_progress := 0
	var last_change := 0
	var peak := 0
	var parked := 0
	var saved := 0
	var destroyed := 0
	var resumed_hits := 0
	var blanks := 0
	var escapes := 0
	var last_escape := 0
	var flights := []
	var blank_group: Array[Shooter] = []
	alternatives.clear()
	launches = 0
	used = false
	while not game.finished and not game.board_cleared and frame < Spam.LIMIT:
		var occupied := Level.SLOTS-game.free_reserve_slots()
		peak = maxi(peak,occupied)
		if frame%interval == 0:
			var before := game.on_belt_count()
			var prefer := THRESHOLD.has(mode) and occupied >= int(THRESHOLD[mode])
			var forced := false
			if mode == "break5" and before < game.belt_limit:
				var stale := frame - maxi(last_change, last_escape) >= 3 * FPS
				var changed := adaptive_tap(game, game.belt_limit - before, occupied, blank_group, stale)
				forced = changed >= 0
				if changed > 0:
					last_escape = frame
					escapes += 1
			if mode == "break" and prefer and frame-maxi(last_progress,last_escape) >= 3*FPS and before < game.belt_limit:
				var available := []
				for col in game.columns:
					if not col.is_empty() and Spam.can_launch(game,col[0],game.belt_limit-before):
						available.append(col[0])
				if available:
					game.send_to_belt(available[rng.randi_range(0,available.size()-1)])
					last_escape = frame
					forced = true
					escapes += 1
			if not forced:
				if mode == "old_plan":
					choose(game,occupied,false)
				elif mode in ["sight", "first_edge"]:
					tap_without_planning(game, mode == "first_edge")
				elif mode in ["color","careful","plan"]:
					decide(game,occupied,mode,branch)
				else:
					Spam.tap(game,prefer,rng,mode=="mixed")
			if game.on_belt_count() > before:
				blank_group.clear()
				assert(game.on_belt_count() == before+game.launch_order(game.pending.back()).size())
				if mode != "old_plan":
					launches += 1
				var s := game.pending.back() as Shooter
				var from_slot := occupied > Level.SLOTS-game.free_reserve_slots()
				if from_slot:
					parked += 1
					if prefer:
						saved += 1
					flights.append([s,s.ammo])
				else:
					last_change = frame
		await process_frame
		frame += 1
		if game.level.destroyed != destroyed:
			last_progress = frame
			destroyed = game.level.destroyed
		for k in range(flights.size()-1,-1,-1):
			var s: Shooter = flights[k][0]
			if s.slot >= 0 or s.ammo == 0 or game.finished or game.board_cleared:
				var hits: int = flights[k][1]-s.ammo
				resumed_hits += hits
				blanks += int(hits == 0 and s.slot >= 0)
				if mode == "break5" and hits == 0 and s.slot >= 0:
					blank_group = game.launch_order(s)
				flights.remove_at(k)
	assert(not used)
	var outcome := "limit"
	if game.board_cleared:
		outcome = "clear"
	elif game.finished:
		outcome = "timeout" if game.time_label and game.time_left <= 0 else "overflow"
	for flight in flights:
		resumed_hits += flight[1]-flight[0].ammo
	var stats := {"id":id,"layout":layout+1,"mode":mode,"trial":trial,"interval":interval,
		"outcome":outcome,"frames":frame,"launches":launches,"peak":peak,"left":game.level.blocks_left(),
		"parked":parked,"preferred":saved,"replay_hits":resumed_hits,"empty_returns":blanks,
		"tail":frame-last_progress,"no_new":frame-last_change,"escapes":escapes}
	if outcome == "limit" or outcome == "timeout":
		var targets := Balance.Builder.Access.targets(game.level)
		var active := game.belt + game.pending + game.entering.keys() + game.slots
		stats.active_useful = active.any(func(s): return s != null and targets.has(s.color))
		stats.front_useful = game.columns.any(func(c): return not c.is_empty() and targets.has(c[0].color))
		stats.busy = Level.SLOTS-game.free_reserve_slots()
		stats.riding = game.on_belt_count()
	if game.finished:
		await process_frame
		await process_frame
	return stats


# Только одиночные пушки пяти испытаний. У трёх стратегий одинаковый
# лимит на ленте. На пустом ходу разрешаем открыть следующую строку.
func decide(game: Game, occupied: int, mode: String, branch: int) -> void:
	var riding := game.on_belt_count()
	var limit := game.belt_limit if game.endgame() else mini(3,game.belt_limit)
	if riding >= limit:
		return
	var options := game.slots.filter(func(s): return s != null)
	for col in game.columns:
		if col:
			options.append(col[0])
	edge = sim.visible_counts(game.level)
	var hits := []
	var fallback := []
	var best: Shooter
	var second: Shooter
	var high := -INF
	var next := -INF
	for s: Shooter in options:
		assert(s.linked.is_empty())
		var team: Array[Shooter] = [s]
		if not game.can_go(s,team):
			continue
		if mode == "color":
			if edge.has(s.color):
				hits.append(s)
			elif s.slot < 0 and riding == 0:
				fallback.append(s)
			continue
		# В режиме careful отключён только бонус за видимую следующую пушку.
		var score := rate(game,team,occupied,mode == "careful")
		if score > high:
			second = best
			next = high
			best = s
			high = score
		elif score > next:
			second = s
			next = score
	if mode == "color":
		var pool := hits if hits else fallback
		if pool:
			best = pool[rng.randi_range(0,pool.size()-1)]
	elif mode == "plan" and second:
		if launches == branch:
			best = second
		elif branch == -1:
			alternatives.append({"move":launches,"pressure":occupied,"gap":high-next})
	if best:
		game.send_to_belt(best)


# Ограниченный поиск в сцене. Первый путь — уже сыгранная партия plan.
# После неудачи каждый раз повторяем тот же префикс, пробуем второй по
# оценке ход в одной точке и с него снова планируем по текущему полю.
func search(board: Level, layout: int, first: Dictionary) -> Dictionary:
	var forks := alternatives.duplicate()
	forks.sort_custom(func(a,b):
		if a.pressure != b.pressure: return a.pressure > b.pressure
		if a.gap != b.gap: return a.gap < b.gap
		return a.move > b.move)
	var result := first.duplicate()
	var attempts := 1
	var spent: int = result.frames
	var actions: int = result.launches
	var chosen := -1
	for fork in forks.slice(0,MAX_BRANCHES):
		if result.outcome == "clear":
			break
		var candidate := await match_scene(board,layout,"plan",first.trial,first.interval,fork.move)
		attempts += 1
		spent += candidate.frames
		actions += candidate.launches
		if candidate.outcome == "clear" or candidate.left < result.left:
			result = candidate
			chosen = fork.move
	result.merge({"attempts":attempts,"branch":chosen,"total_frames":spent,"total_launches":actions})
	result.mode = "search"
	return result


# Mirror the ordinary blind roll before applying observable reserve pressure.
# -1 no legal move, 0 ordinary group, 1 genuinely different group.
func adaptive_tap(game: Game, free: int, occupied: int, blank: Array[Shooter], stale: bool) -> int:
	var stored: Array[Shooter] = []
	var fresh: Array[Shooter] = []
	for s in game.slots:
		if s and Spam.can_launch(game, s, free):
			stored.append(s)
	for col in game.columns:
		if not col.is_empty() and Spam.can_launch(game, col[0], free):
			fresh.append(col[0])
	var pool := stored.duplicate()
	if occupied < Level.SLOTS or stored.is_empty():
		pool.append_array(fresh)
	if pool.is_empty():
		return -1
	var original: Shooter = pool[rng.randi_range(0, pool.size() - 1)]
	var options: Array[Shooter] = []
	if stale and not fresh.is_empty() and stored.has(original):
		options = fresh
	elif occupied >= Level.SLOTS - 1 or blank.has(original):
		for s in stored:
			if not blank.has(s):
				options.append(s)
		if options.is_empty() and blank.has(original):
			options = fresh
	var pick := original
	if not options.is_empty() and not options.has(original):
		pick = options[rng.randi_range(0, options.size() - 1)]
	game.send_to_belt(pick)
	return int(pick != original)

# Смотрим только на видимые цвета. Никакой оценки заряда, следующего ряда
# или будущих попаданий. Планки ворот за границей поля тоже видны игроку.
static func seen_colors(board: Level, edge_only: bool) -> Dictionary:
	var colors := {}
	if edge_only:
		for side in 4:
			for lane in board.size:
				var pos := board.first_block(side, lane)
				if pos.x >= 0 and not board.hidden_blocks.has(pos) and not board.ice.has(pos) and not board.glacier.has_point(pos):
					colors[board.get_cell(pos.x, pos.y)] = true
	else:
		for side in board.barrier_lengths.size():
			if board.barrier_lengths[side] > 0:
				colors[board.barrier_keys[side]] = true
		for i in board.cells.size():
			var key := board.cells[i]
			if key == "" or colors.has(key):
				continue
			@warning_ignore("integer_division")
			var pos := Vector2i(i % board.size, i / board.size)
			if not board.hidden_blocks.has(pos) and not board.ice.has(pos) and not board.glacier.has_point(pos):
				colors[key] = true
	colors.erase("")
	return colors


func tap_without_planning(game: Game, first: bool) -> void:
	var free := game.belt_limit - game.on_belt_count()
	if free <= 0:
		return
	var choices: Array[Shooter] = []
	for col in game.columns:
		if not col.is_empty() and Spam.can_launch(game, col[0], free):
			choices.append(col[0])
	for s in game.slots:
		if s and Spam.can_launch(game, s, free):
			choices.append(s)
	if choices.is_empty():
		return
	var colors := seen_colors(game.level, first)
	var pick := visible_pick(choices, colors, first, rng)
	game.send_to_belt(pick)


# Порядок обхода — передний ряд слева направо, затем запас.
# Если совпадения нет, игрок всё равно пробует доступную панду.
static func visible_pick(choices: Array[Shooter], colors: Dictionary, first: bool, random: RandomNumberGenerator) -> Shooter:
	var matches: Array[Shooter] = []
	for panda in choices:
		if not panda.hidden and colors.has(panda.color):
			if first:
				return panda
			matches.append(panda)
	if first:
		return choices[0]
	var pool := matches if not matches.is_empty() else choices
	return pool[random.randi_range(0, pool.size() - 1)]
