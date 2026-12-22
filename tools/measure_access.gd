extends "res://tools/measure_difficulty.gd"

# Godot --headless --fixed-fps 60 -s tools/measure_access.gd
const Access = preload("res://tools/block_access.gd")
const Trials = preload("res://scripts/trials.gd")
var moves := []


func choose(game: Game, occupied: int, allow_pick: bool, full_belt := false) -> void:
	var before := launches
	super.choose(game,occupied,allow_pick,full_belt)
	if launches != before:
		var s: Shooter = game.pending.back()
		moves.append([s.color,s.ammo,game.level.destroyed])


func run() -> void:
	var profile := ConfigFile.new()
	Progress.test_config = profile
	var args := OS.get_cmdline_user_args()
	var count := 0
	var snapshots := 0
	var ok := true
	for id in Trials.CARDS.size():
		if not args.is_empty() and str(id+1) not in args: continue
		var card: Dictionary = Trials.CARDS[id]
		Trials.begin(id)
		for variant in card.layouts.size():
			for interval in INTERVALS:
				moves = []
				var trace := Access.new()
				var result := await measure(Trials.STAGE,variant,interval,trace.observe)
				var game := current_scene as Game
				if result.is_empty() or game.level.name != card.name or moves.size() != launches \
						or trace.samples.size() != Access.BANDS or trace.previous != trace.total:
					push_error("Сбой №120 %s, раскладка %d, интервал %d" % [card.name,variant+1,interval])
					ok = false
					break
				var report := trace.report()
				report.merge({"id":id+1,"name":card.name,"layout":variant+1,
					"interval":interval,"moves":moves,"raw":result.raw})
				print("access ",JSON.stringify(report))
				count += 1
				snapshots += trace.samples.size()
			if not ok: break
		Trials.close()
		assert(Progress.test_config == profile)
		if not ok: break
	Trials.return_to_list = false
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	if ok and count > 0:
		print("PASS access ",count," runs / ",snapshots," snapshots")
		quit(0)
	else:
		quit(1)
