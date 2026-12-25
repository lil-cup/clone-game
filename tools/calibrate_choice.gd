extends "res://tools/storage_loss.gd"

# Тот же расход основного генератора, что в mixed. Дополнительная
# случайная величина уточняет выбор внутри половины интервала.
func trace_storage(board: Level, k: int, trial: int, mode: String) -> Array:
	if not mode.begins_with("p"):
		return await super.trace_storage(board,k,trial,mode)
	var percent := int(mode.substr(1))
	var fine := RandomNumberGenerator.new()
	fine.seed = 751 + k + trial*100
	var game := await start_match(board,0,k,trial)
	assert(not game.time_label and game.slots.size()==5 and game.belt_limit==5)
	var frame := 0
	var last := 0
	var full := 0
	var from_column := 0
	var destroyed := 0
	var reached := false
	var both := 0
	var picked := 0
	while not game.finished and not game.board_cleared and frame < Spam.LIMIT:
		var filled := game.free_reserve_slots()==0
		if filled: reached = true
		if frame%Spam.TAP_FRAMES == 0:
			var opts := options_for(game,false,false)
			if opts:
				var stored := []
				var fresh := []
				for s in opts:
					if s.slot>=0: stored.append(s)
					else: fresh.append(s)
				var mixed := not stored.is_empty() and not fresh.is_empty()
				if mixed:
					var half := rng.randi_range(0,1)
					var roll := (1-half)*50+fine.randi_range(0,49)
					opts = fresh if roll < (percent if filled else 50) else stored
				var chosen: Shooter = opts[rng.randi_range(0,opts.size()-1)]
				if filled:
					full+=1
					if chosen.slot<0: from_column+=1
					if mixed:
						both+=1
						if chosen.slot<0: picked+=1
				game.send_to_belt(chosen)
		await process_frame
		frame+=1
		if game.level.destroyed!=destroyed:
			last=frame
			destroyed=game.level.destroyed
	var outcome := "clear" if game.board_cleared else ("overflow" if game.finished else "limit")
	if outcome=="overflow": assert(game.free_reserve_slots()==0)
	var row := [k,mode,trial,outcome,frame,frame-last,reached,full,from_column,full-from_column,both,picked,game.free_reserve_slots()]
	if game.finished:
		await process_frame
		await process_frame
	return row
