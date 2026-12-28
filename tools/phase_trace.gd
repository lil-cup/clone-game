extends "res://tools/campaign_batch.gd"

# Observe the real planner. Bucket by destroyed blocks, never by elapsed time.
var windows := []
var flights := {}
var initial := 0
var tempo := 27


func record_phase(_level: Level, frame: int, _starts: int, game: Game) -> void:
	var phase := clampi(int(5.0*(initial-game.blocks_remaining)/initial),0,4)
	var w: Dictionary = windows[phase]
	for s in flights.keys():
		if not is_instance_valid(s) or s.ammo == 0:
			flights.erase(s)
		elif s.slot >= 0:
			w.empty_returns += int(s.ammo == flights[s])
			flights.erase(s)
	for s in game.pending:
		if not flights.has(s):
			flights[s] = s.ammo
	if frame % tempo != 0 or game.board_cleared:
		return
	var edge := sim.visible_counts(game.level)
	var occupied := Level.SLOTS-game.free_reserve_slots()
	w.peak = maxi(w.peak,occupied)
	w.samples += 1
	var useful := 0
	var teams := {}
	var depth := 99
	for col in game.columns:
		for j in col.size():
			if edge.has(col[j].color):
				depth = mini(depth,j)
				break
		if col and Spam.can_launch(game,col[0],game.belt_limit-game.on_belt_count()):
			teams[game.launch_order(col[0])[0]] = game.launch_order(col[0])
	for s in game.slots:
		if s and Spam.can_launch(game,s,game.belt_limit-game.on_belt_count()):
			teams[game.launch_order(s)[0]] = game.launch_order(s)
	for team in teams.values():
		useful += int(team.any(func(p): return edge.has(p.color)))
	w.options += useful
	if depth < 99:
		w.depth += depth
		w.found += 1
	if w.samples == 1:
		w.left = game.columns.map(func(col): return col.size())
		w.edge = edge


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var n := int(job.level)
	var packs := Packs.new()
	var board := packs.open_playable(n)
	assert(packs.signature(n)==job.signature and packs._maps[n].map==job.map)
	board.cache_lane_fronts()
	var builder := Builder.new()
	for test in restore_numbers(job.tests):
		var slot: int = test.slot
		board.campaign_layouts = restore_numbers(job.layouts)
		board.campaign_layouts[slot] = test.entry
		var cols: Array[Array] = []
		cols.assign(test.entry.columns)
		if not Level.valid_pipes(cols) or not board.valid_locks(cols):
			continue
		var proof := -1
		for i in 4:
			if builder.solved(board,cols,i):
				proof=i
				break
		if proof<0: continue
		var stats := []
		for delay in job.tempos:
			tempo = int(delay)
			var game := await start_match(board,n,slot,int(job.get("seed",11000))+tempo)
			initial = game.blocks_remaining
			flights.clear()
			windows.clear()
			for i in 5:
				windows.append({"samples":0,"peak":0,"empty_returns":0,"options":0,"depth":0,"found":0})
			var result := await measure_loaded(game,n,tempo,record_phase.bind(game))
			stats.append([result.get("raw"),windows.duplicate(true),last_outcome.outcome])
			if not result and not job.has("holdout"): break
		if job.has("holdout"):
			for i in int(job.holdout):
				for strategy in ["reserve5","break5","mixed","random"]:
					var attempt := await match_scene(board,slot,strategy,int(job.seed)+i,Spam.TAP_FRAMES)
					print("run ",JSON.stringify([slot,strategy,i,attempt.outcome,attempt.frames,attempt.escapes]))
		print("trace ",JSON.stringify([test.id,slot,proof,stats]))
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	if current_scene: unload_current_scene()
	flights.clear()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS trace")
	quit()
