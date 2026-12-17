extends SceneTree

const Music := preload("res://scripts/soundtrack.gd")


func _initialize() -> void:
	run.call_deferred()


# В тестовом режиме нет записи на диск. Моделируем две ревизии до и после выдачи.
func snapshot(revision: int) -> ConfigFile:
	var copy := ConfigFile.new()
	assert(copy.parse(Progress.test_config.encode_to_text()) == OK)
	copy.set_value("save", Progress.REVISION_KEY, revision)
	return copy


func run() -> void:
	Progress.test_config = ConfigFile.new()
	for index in 199:
		assert(Progress.complete(index))
	Progress.write("daily_count", 6)
	Progress.write("daily_date", 20000101)
	var before := snapshot(10)
	assert(Progress.claim_daily() == 120)
	assert(Progress.complete(199))
	var after := snapshot(11)
	for cfg in [Progress.newest_config(before, after), Progress.newest_config(after, before)]:
		Progress.test_config = cfg
		assert(Progress.completed() == 200 and not Progress.complete(199))
		assert(Progress.claim_daily() == 0)
		assert(Progress.coins() == 8120 and Progress.crystals() == 78)
	# Следующая локальная дата открывает первый день нового цикла.
	Progress.write("daily_date", 20000102)
	assert(Progress.claim_daily() == 40)
	Progress.test_config = Progress.newest_config(snapshot(12), before)
	assert(Progress.claim_daily() == 0 and Progress.coins() == 8160)
	print("PASS смена дня, восстановление и награды №200")

	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	Game.level_index = 0
	var player: AudioStreamPlayer
	var tracks := {"menu": Music.MENU, "shop": preload("res://sounds/pocket_parade.mp3"), "game": Music.LEVEL}
	for scene in ["menu", "shop", "game", "game", "menu"]:
		change_scene_to_file("res://scenes/%s.tscn" % scene)
		await scene_changed
		for i in 12:
			await process_frame
		if player == null:
			player = Music.player
		assert(player == Music.player and player.playing)
		assert(player.stream == tracks[scene])
	player.stop()
	unload_current_scene()
	for i in 15:
		OS.delay_msec(15)
		await process_frame
	print("PASS музыка меню, магазина, игры и повтора")
	quit()
