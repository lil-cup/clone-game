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
	assert(Progress.claim_daily() == {"coins": 1000, "lives": 2})
	assert(Progress.complete(199))
	var after := snapshot(11)
	for cfg in [Progress.newest_config(before, after), Progress.newest_config(after, before)]:
		Progress.test_config = cfg
		assert(Progress.completed() == 200 and not Progress.complete(199))
		assert(Progress.claim_daily().is_empty())
		assert(Progress.coins() == 9000 and Progress.lives() == 7 and Progress.crystals() == 78)
	# Следующая локальная дата открывает первый день нового цикла.
	Progress.write("daily_date", 20000102)
	assert(Progress.claim_daily() == {"coins": 200})
	Progress.test_config = Progress.newest_config(snapshot(12), before)
	assert(Progress.claim_daily().is_empty() and Progress.coins() == 9200)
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
