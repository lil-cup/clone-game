extends "res://tools/decision_pilot.gd"

const LOAD_TARGET := [2,3,4,5,3]
const USEFUL := [0.65,0.50,0.35,0.25,0.45]


# В начале волны оставляем часть заряда до открытия следующего участка.
# В конце сокращаем заряд до видимой порции, чтобы освободить ячейку.
func redistribute(entry: Dictionary, history: Array, seed_id: int) -> int:
	var groups := {}
	var waves: int = MOMENTS[goal.tier]+seed_id%2
	for col in entry.columns:
		for j in range(entry.depth,col.size()):
			var gun: Dictionary = col[j]
			var progress: float = float(j)/col.size()
			var at := history.find_custom(func(h): return h.progress >= progress)
			if at < 0: continue
			var edge: int = history[at].edge.get(gun.color,0)
			var delay := gain(history,at,gun)
			var rising := fmod(progress*waves,1.0)<0.55
			var value: float = delay+float(gun.ammo-edge)/gun.ammo if rising else -float(edge)/gun.ammo
			if not groups.has(gun.color): groups[gun.color] = []
			groups[gun.color].append({"gun":gun,"edge":edge,"value":value})
	var changed := 0
	for group in groups.values():
		group.sort_custom(func(a,b): return a.value < b.value)
		for j in range(group.size()/2):
			var donor: Dictionary = group[j]
			var receiver: Dictionary = group[-1-j]
			if donor.value >= 0 or receiver.value <= 0: continue
			var amount := mini(5+5*int(id in [2,3]),donor.gun.ammo-Level.MIN_AMMO)
			amount = mini(amount,40-receiver.gun.ammo)
			if amount <= 0: continue
			donor.gun.ammo -= amount
			receiver.gun.ammo += amount
			changed += 1
	return changed


# Прогноз по очередям. Одинаковая относительная глубина в разных колонках
# лишь приближает реальный выбор игрока, поэтому затем запускаем сцену.
func coverage(entry: Dictionary, history: Array) -> float:
	var error := 0.0
	for point in history:
		var useful := 0
		for col in entry.columns:
			var gun: Dictionary = col[floori(point.progress*col.size())]
			useful += int(point.edge.get(gun.color,0) >= gun.ammo*Model.GOOD_FRACTION)
		error += absf(float(useful)/entry.columns.size()-USEFUL[id])
	return error/history.size()


func search_slot(board: Level, _row: Dictionary, slot: int, batch: int) -> Dictionary:
	var source: Dictionary = board.campaign_layouts[slot]
	var key: int = goal.level*100000 + id*10000 + slot*1000 + batch*100
	var seen := board.campaign_layouts.duplicate(true)
	var best := {}
	var tested := 0
	for k in 24:
		var base := source
		if k%3 == 2:
			base = Layers.arrange_chain(board,source,key+k)
		if not base: continue
		var history := trace_art(board,base,key+k)
		if history.is_empty(): continue
		var option := schedule_guns(base,history,key+k)
		if not option: continue
		var entry: Dictionary = option.entry
		var changes := redistribute(entry,history,key+k)
		if not layers.validate(board,goal,entry,seen): continue
		seen.append(entry)
		var quick := quick_check(board,entry,slot,k)
		var game := await start_match(board,id,slot,4610,entry)
		var load_by_phase := [0,0,0,0,0,0,0,0,0,0]
		var total := game.blocks_remaining
		var observe := func(_level,frame,_launches):
			if frame%4 != 0: return
			var index := mini(9,floori(10.0*(total-game.blocks_remaining)/total))
			load_by_phase[index] = maxi(load_by_phase[index],Level.SLOTS-game.free_reserve_slots())
		var result := await measure_loaded(game,goal.level,27,observe)
		if not result: continue
		tested += 1
		var d := Model.normalize(result.raw,Balance.X31,Balance.X26)
		var missing := maxi(0,MOMENTS[goal.tier]-peaks(result.profile))
		var cost: float = absf(d-goal.d_target)+35*Phases.deviation(goal,quick.rate)+4*quick.buried
		cost += 12*coverage(entry,history)+3*missing+3*absf(load_by_phase.max()-LOAD_TARGET[id])
		cost += 1.5*maxi(0,load_by_phase.count(Level.SLOTS)-2)
		if not best or cost < best.cost:
			if await sample_route(board,slot,entry,36):
				best = {"entry":entry,"cost":cost,"transfers":changes,"load":load_by_phase}
		if tested >= 5 and best: break
	if not best: return source
	print("pressure ",JSON.stringify([slot,best.transfers,best.load]))
	return best.entry
