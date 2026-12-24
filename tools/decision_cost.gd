extends "res://tools/campaign_batch.gd"

# Те же допустимые нажатия и порядок перебора, что в Spam.tap.
func options_for(game: Game, full: bool, escape: bool) -> Array:
	var available := []
	var free := game.belt_limit-game.on_belt_count()
	if free <= 0: return available
	if not escape:
		for s in game.slots:
			if s and Spam.can_launch(game,s,free): available.append(s)
	if available.is_empty() or not full:
		for col in game.columns:
			if col and Spam.can_launch(game,col[0],free): available.append(col[0])
	if escape and available.is_empty(): return options_for(game,full,false)
	return available


func useful(game: Game, s: Shooter, targets: Dictionary) -> bool:
	for member in game.launch_order(s):
		if member.ammo > 0 and targets.has(member.color): return true
	return false


func trace_game(board: Level, slot: int, trial: int, mode: String, force: int) -> Dictionary:
	# match_scene использует унаследованный id=0 для последовательности нажатий.
	var game := await start_match(board,0,slot,trial)
	var frame := 0
	var last := 0
	var last_escape := 0
	var destroyed := 0
	var visible := Balance.Builder.Access.targets(game.level)
	var duration := 0
	var full_since := -1
	var spans := []
	var actions := []
	var flights := []
	var interventions := []
	var escapes := 0
	var at_start := visible.size()
	var censored := 0
	while not game.finished and not game.board_cleared and frame < Spam.LIMIT:
		var busy := Level.SLOTS-game.free_reserve_slots()
		if busy == Level.SLOTS:
			duration += 1
			if full_since < 0: full_since = frame
		elif full_since >= 0:
			spans.append(frame-full_since)
			full_since = -1
		if frame%Spam.TAP_FRAMES == 0:
			var escape := mode=="break5" and busy==Level.SLOTS and frame-maxi(last,last_escape)>=3*FPS
			var opts := options_for(game,busy==Level.SLOTS and mode!="random",escape)
			if opts:
				var chosen: Shooter = opts[rng.randi_range(0,opts.size()-1)]
				if escape and chosen.slot<0:
					last_escape=frame
					escapes+=1
				var good := []
				var bad := []
				for s in opts:
					if useful(game,s,visible): good.append(s)
					else: bad.append(s)
				var mixed := not good.is_empty() and not bad.is_empty()
				if interventions.size()<absi(force) and mixed:
					var pick := good if force>0 else bad
					chosen=pick[(trial+slot+interventions.size())%pick.size()]
					interventions.append([frame,busy,destroyed,good.size(),bad.size()])
				var group := game.launch_order(chosen)
				var reserve := chosen.slot>=0
				# Кадр, запас, видимые цвета, полезные/все кнопки, выбор, источник,
				# размер группы, заряды, расход, завершившие полёт, пауза, прогресс.
				var record := [frame,busy,visible.size(),good.size(),opts.size(),int(useful(game,chosen,visible)),int(reserve),group.size(),0,0,0,frame-last,destroyed]
				for member in group:
					record[8]+=member.ammo
					flights.append([member,member.ammo,record])
				actions.append(record)
				game.send_to_belt(chosen)
		await process_frame
		frame+=1
		if game.level.destroyed!=destroyed:
			last=frame
			destroyed=game.level.destroyed
			visible=Balance.Builder.Access.targets(game.level)
		for j in range(flights.size()-1,-1,-1):
			var flight: Array=flights[j]
			var s: Shooter=flight[0]
			if s.slot>=0 or s.ammo==0:
				flight[2][9]+=flight[1]-s.ammo
				flight[2][10]+=1
				flights.remove_at(j)
	if full_since>=0: censored=frame-full_since
	var outcome := "clear" if game.board_cleared else ("overflow" if game.finished else "limit")
	var result := {"mode":mode,"trial":trial,"force":force,"outcome":outcome,"frames":frame,
		"full":duration,"waits":spans,"censored":censored,"actions":actions,"tail":frame-last,
		"escapes":escapes,"changes":interventions,"initial":at_start,"destroyed":destroyed}
	if game.finished:
		await process_frame
		await process_frame
	return result


func run() -> void:
	Progress.test_config=ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	var job: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var n:=int(job.level)
	var packs:=Packs.new()
	packs.open_playable(n)
	assert(packs.signature(n)==job.signature)
	var data: Dictionary=packs._maps[n].duplicate(true)
	data.map=job.map
	var board:=Packs.new(func(_first):return {n:data}).open(n)
	board.campaign_layouts=restore_numbers(job.layouts)
	board.cache_lane_fronts()
	for i in range(int(job.begin),int(job.end)):
		for mode in job.modes:
			for force in job.forces:
				var result := await trace_game(board,int(job.slot),13000+i,mode,int(force))
				print("obs ",JSON.stringify(result))
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12: await process_frame
	print("PASS factors")
	quit()
