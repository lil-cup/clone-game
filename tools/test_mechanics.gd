extends "res://tools/measure_difficulty.gd"

const LESSONS := [14,30,40,41,50,55,70,85,100,110,120,140,160,171,200]
const FEATURES := {30:"plates",40:"keys",55:"barrier_lengths",70:"sources",85:"hidden_blocks",
	100:"snake",120:"walls",140:"egg_cells",200:"ice"}
const LINKS := {14:2,50:3,110:4,160:5}


func verify(n: int, variant: int) -> bool:
	Game.prepare_level(n-1)
	var board := Game.prepared_level
	if FEATURES.has(n) and board.get(FEATURES[n]).is_empty(): return false
	var record := await measure(n,variant,30)
	if last_outcome.is_empty() or last_outcome.concurrent == 0: return false
	if LINKS.has(n) and last_outcome.largest != LINKS[n]: return false
	if n == 171 and last_outcome.dispensed == 0: return false
	if n == 41 and not last_outcome.has("seconds_left"): return false
	if record.is_empty():
		# Реальное переполнение тоже должно воспроизводиться. Без победы нет D.
		if last_outcome.outcome != "overflow" or n != 110: return false
		record = last_outcome.duplicate()
	record.level = n
	record.layout = variant+1
	record.lesson = Level.Campaign.lesson_at(n)
	print("verified ",JSON.stringify(record))
	return true


# Укороченный таймер живёт только в контрольной сцене.
func deadline() -> bool:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip",1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Game.level_index = 40
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	game.time_left = 0.5
	var result := await measure_loaded(game,41,30)
	return result.is_empty() and last_outcome.get("outcome") == "timeout" and last_outcome.seconds_left == 0


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var levels := LESSONS if args.is_empty() else Array(args).map(func(n): return int(n))
	var ok := true
	for n in levels:
		var wins := 0
		for variant in (4 if n == 110 else 1):
			if not await verify(n,variant):
				push_error("Не подтверждён замер №%d/%d" % [n,variant+1])
				ok = false
				break
			wins += int(last_outcome.outcome == "clear")
		if wins == 0: ok = false
	if 41 in levels and not await deadline():
		push_error("Не подтверждён таймер")
		ok = false
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	if ok: print("PASS ",levels.size())
	quit(0 if ok else 1)
