extends "res://tools/measure_scene.gd"

# Godot --headless --fixed-fps 60 -s tools/measure_difficulty.gd
const Model = preload("res://tools/difficulty_model.gd")
const Goals = preload("res://tools/generation_plan.gd")
const SAMPLE := [26, 28, 29, 31, 49]
const INTERVALS := [21, 26, 30, 34, 39]
const NORMAL := 31
const HARD := 26


func run() -> void:
	var results := {}
	var raw := {}
	var ok := true
	for n in SAMPLE:
		var layouts := []
		for variant in Level.Campaign.describe(n).variants:
			var runs := []
			for interval in INTERVALS:
				var record := await measure(n, variant, interval)
				if record.is_empty():
					push_error("Нет результата для №%d, вариант %d, интервал %d" % [n, variant + 1, interval])
					ok = false
					break
				record.interval = interval
				runs.append(record)
			if not ok: break
			layouts.append(Model.mean(runs.map(func(r): return r.raw)))
			print("layout ", JSON.stringify({"level": n, "variant": variant + 1, "runs": runs}))
		if not ok: break
		results[n] = layouts
		raw[n] = Model.mean(layouts)
	if ok and raw[HARD] <= raw[NORMAL]:
		push_error("Нельзя откалибровать шкалу — проверьте эталоны")
		ok = false
	if ok:
		var plan := Goals.Schedule.generate()
		for n in SAMPLE:
			var goal := Goals.profile(plan[n-1])
			var comparison := Goals.compare(goal,raw[n],raw[NORMAL],raw[HARD])
			var value: float = comparison.score
			var variants: Array = results[n].map(func(v): return Model.normalize(v, raw[NORMAL], raw[HARD]))
			print("result ", JSON.stringify({"level": n, "raw": raw[n], "score": value,
				"tier": Model.tier(value), "variants": variants,
				"planned_tier":goal.tier, "d_target":goal.d_target,
				"delta":comparison.delta, "within":comparison.within}))
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit(0 if ok else 1)


func describe_panda(s: Shooter) -> Dictionary:
	return {"color": s.color, "ammo": s.ammo, "hidden": s.hidden, "lock": s.lock_id}


func take_snapshot(game: Game, occupied: int) -> Dictionary:
	var cols := []
	for col in game.columns:
		cols.append(col.map(describe_panda))
	var slots := []
	for s in game.slots:
		if s and s.state == Shooter.State.IN_SLOT:
			slots.append(describe_panda(s))
	return Model.snapshot(game.level, sim.visible_counts(game.level), cols, slots, occupied)


# Возврат или переход на следующий круг завершает измерение первого круга.
# Полностью разряженная панда исчезает, остаток у неё нулевой.
func check_laps(tracked: Array) -> void:
	for i in range(tracked.size() - 1, -1, -1):
		var lap: Dictionary = tracked[i]
		if not is_instance_valid(lap.panda) or lap.panda.ammo == 0:
			tracked.remove_at(i)
		elif lap.panda.slot >= 0 or lap.panda.distance < lap.distance:
			lap.band.left += lap.panda.ammo
			tracked.remove_at(i)
		else:
			lap.distance = lap.panda.distance


# Только одиночные панды пилотных карт. Не меняем ни профиль, ни очередь на диске.
func measure(n: int, variant: int, interval: int, observe := Callable()) -> Dictionary:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	Progress.write("campaign_layout_%d" % (n - 1), variant)
	Progress.set_speed_boost_enabled(false)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Game.level_index = n - 1
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	if paused or game.speed_boost_active or not is_equal_approx(game.get_process_delta_time(), 1.0 / FPS):
		push_error("Нужна скорость ×1 и --fixed-fps 60")
		return {}
	if not game.pipes.is_empty(): return {}
	for col in game.columns:
		for s in col:
			if not s.linked.is_empty(): return {}
	var total := game.blocks_remaining
	var bands := []
	for i in Model.BANDS:
		bands.append({"frames": 0, "peak": 0, "ammo": 0, "left": 0, "metrics": {}})
	var tracked := []
	var frame := 0
	var pressured := 0
	var events := 0
	var blocked := false
	launches = 0
	used = false
	while not game.finished and not game.board_cleared and frame < 300 * FPS:
		if observe.is_valid(): observe.call(game.level, frame, launches)
		check_laps(tracked)
		var occupied := Level.SLOTS - game.free_reserve_slots()
		var index := floori(float(total - game.blocks_remaining) * Model.BANDS / total)
		var band: Dictionary = bands[index]
		if band.frames == 0:
			band.metrics = take_snapshot(game, occupied)
		band.frames += 1
		band.peak = maxi(band.peak, occupied)
		pressured += int(occupied >= 4)
		if frame % interval == 0:
			var front := []
			for col in game.columns:
				if not col.is_empty(): front.append(col[0])
			var idle := game.on_belt_count() == 0
			var before := launches
			choose(game, occupied, false)
			if before < launches:
				# Отдельно считаем вынужденные пустые запуски на свободной ленте.
				var chosen: Shooter
				for s in front:
					if s.column < 0:
						chosen = s
						break
				var forced := idle and chosen != null and not edge.has(chosen.color)
				if forced:
					for other in front:
						if other != chosen and other.lock_id.is_empty() and edge.has(other.color):
							forced = false
					for other in game.slots:
						if other and other.state == Shooter.State.IN_SLOT and edge.has(other.color):
							forced = false
				if forced and not blocked: events += 1
				blocked = forced
				if chosen:
					band.ammo += chosen.ammo
					tracked.append({"panda": chosen, "band": band, "distance": 0.0})
		await process_frame
		frame += 1
	if not game.board_cleared or used: return {}
	if observe.is_valid(): observe.call(game.level, frame, launches)
	check_laps(tracked)
	if not tracked.is_empty(): return {}
	return Model.summarize(bands, events, launches, pressured, frame)
