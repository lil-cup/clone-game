extends "res://tools/measure_strategies.gd"

# Первые контрольные старты из отчёта этапа 6. Проверяем восстановление
# очередей и показания счётчиков на разных исходах, включая игровой таймер.
const REFERENCE := [
	[["clear",7657,0],["clear",11421,0]],
	[["limit",18000,766],["clear",9666,0]],
	[["limit",18000,215],["clear",10899,0]],
	[["limit",18000,517],["overflow",10219,190]],
	[["timeout",9001,714],["clear",7355,0]],
]


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	for i in 5:
		id = i
		var board := stage_six()
		var saved := board.campaign_layouts.duplicate(true)
		var replay := await match_scene(board,0,"reserve",100,6)
		var plan := await match_scene(board,0,"plan",500,21)
		assert([replay.outcome,replay.frames,replay.left] == REFERENCE[i][0])
		assert([plan.outcome,plan.frames,plan.left] == REFERENCE[i][1])
		assert(replay.preferred <= replay.parked and replay.parked <= replay.launches)
		assert(replay.replay_hits <= board.blocks_left()-replay.left)
		var result := await search(board,0,plan)
		assert(result.attempts <= MAX_BRANCHES+1 and result.total_frames >= plan.frames)
		if plan.outcome == "clear":
			assert(result.attempts == 1 and result.frames == plan.frames)
		else:
			assert(result.attempts > 1)
		assert(board.campaign_layouts == saved and board.destroyed == 0)
	assert(Trials.CARDS == original)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS этап 7, пять карт, четыре исхода, повтор поиска и неизменность образцов")
	quit()
