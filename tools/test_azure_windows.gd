extends SceneTree

const Soundtrack := preload("res://scripts/soundtrack.gd")


func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func wait_frames(n := 12) -> void:
	for i in n:
		await process_frame


func tap(target: Control) -> void:
	var pos := target.get_global_rect().get_center()
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = pos
		click.pressed = down
		root.push_input(click, true)
		await process_frame


func check_fit(item: Control) -> void:
	var rect := item.get_global_rect()
	assert(rect.has_area() and root.get_visible_rect().encloses(rect), str(item.name, " ", rect))


func pause_action(game: Game, caption: String) -> void:
	for b in game.result_buttons.get_children():
		if b is Button and b.text == caption:
			await tap(b)
			await wait_frames(22)
			return
	assert(false, caption)


func check_speed() -> void:
	Progress.write("campaign_completed", 9)
	Progress.write("daily_count", 3)
	assert(Progress.claim_daily(4) == {"speed":30})
	assert(not Progress.start_speed_trial() and not Progress.can_use_speed_boost())
	assert(Progress.read("speed_trial_until") == 0)
	var saved := Progress.test_config.encode_to_text()
	Progress.test_config = ConfigFile.new()
	assert(Progress.test_config.parse(saved) == OK)
	Progress.write("campaign_completed", 13)
	assert(Progress.speed_access() == Progress.SpeedAccess.LOCKED)
	assert(Progress.complete(13))
	assert(Progress.speed_minutes() == 60 and Progress.start_speed_trial())
	var deadline := Progress.read("speed_trial_until")
	assert(abs(deadline - Progress.now() - 3600) <= 1)
	assert(Progress.read("speed_minutes") == 0)
	for state in [Progress.SpeedAccess.TRIAL, Progress.SpeedAccess.EXPIRED, Progress.SpeedAccess.OWNED]:
		Progress.write("daily_count", 10)
		Progress.write("daily_date", 20000101)
		if state == Progress.SpeedAccess.EXPIRED:
			Progress.write("speed_trial_until", Progress.now() - 5)
		elif state == Progress.SpeedAccess.OWNED:
			Progress.write("speed_boost", 1)
		assert(Progress.speed_access() == state)
		assert(Progress.claim_daily(4) == {"speed":30})
		assert(Progress.claim_daily(4).is_empty())
		if state == Progress.SpeedAccess.TRIAL:
			assert(Progress.read("speed_trial_until") == deadline + 1800)
		elif state == Progress.SpeedAccess.EXPIRED:
			assert(abs(Progress.read("speed_trial_until") - Progress.now() - 1800) <= 1)
		else:
			assert(Progress.has_speed_boost())
		assert(not Progress.start_speed_trial())
	print("PASS подарок ×2 до №15, продление, повторный запуск и постоянный доступ")


func calendar() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("campaign_completed", 18)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	await wait_frames()
	var menu := current_scene
	menu.show_daily_rewards()
	var panel = menu.daily_rewards
	for viewport in [Vector2i(320, 568), Vector2i(405, 820), Vector2i(1280, 720)]:
		root.size = viewport
		await wait_frames()
		for tile in panel.tiles:
			check_fit(tile)
			assert(tile.disabled == (tile != panel.tiles[0]))
	await tap(panel.tiles[6])
	assert(Progress.coins() == 0 and panel.visible)
	for i in 7:
		Progress.write("daily_date", 20000101)
		panel.refresh()
		await tap(panel.tiles[i])
		await tap(panel.tiles[i])
		assert(panel.visible and panel.tiles[i].disabled and Progress.read("daily_count") == i + 1)
		assert(menu.coins_label.text == str(Progress.coins()))
		await create_timer(0.5).timeout
		assert(panel.tiles[i].scale == Vector2.ONE)
	assert(Progress.lives() == 8 and Progress.coins() == 1700)
	assert(Progress.speed_minutes() == 60 and menu.speed_caption.text == "60 мин")
	for id in ["slot", "shuffle", "pick"]:
		assert(Progress.boosters(id) == 1)
	panel.hide()
	menu.show_speed_offer()
	await menu.settings_panel.entrance.finished
	var offer = menu.settings_buttons.get_node("SpeedOffer")
	check_fit(menu.settings_card)
	assert("60" in offer.primary.text)
	await tap(offer.primary)
	assert(Progress.speed_boost_enabled() and not menu.settings_panel.visible)
	print("PASS нажатия на все семь подарков, обновление счётчиков и запуск ×2")


func pause_audio() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("campaign_completed", 40)
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Game.level_index = 40
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	await wait_frames()
	var game := current_scene as Game
	game.show_pause()
	assert(game.result_panel.modulate == Color.WHITE and game.result_panel.center.scale.x < 1.0)
	var time := game.time_left
	var belt := game.belt_clock
	var track := Soundtrack.player.stream
	await wait_frames(24)
	if game.result_panel.entrance.is_running():
		await game.result_panel.entrance.finished
	assert(paused and game.timed_round)
	var buttons := game.result_buttons.get_children()
	var titles := ["Продолжить", "Заново", "В меню", "Сменить уровень", "Настройки"]
	var colors := [UI.Finish.GREEN, Color("ffd52b"), UI.DANGER, UI.ROW, UI.ROW]
	assert(buttons.size() == titles.size())
	for i in buttons.size():
		assert(buttons[i].text == titles[i] and buttons[i].get_theme_stylebox("normal").bg_color == colors[i])
	for button in buttons:
		assert(button.has_node("LeadingIcon") and button.alignment == HORIZONTAL_ALIGNMENT_LEFT)
		assert(button.has_node("Chevron") == (button.text in ["Настройки", "Сменить уровень"]))
		assert(button.get_node("LeadingIcon").size == Vector2(40, 40))
	assert(game.result_panel.center.scale == Vector2.ONE)
	var entrance := game.result_panel.entrance
	await pause_action(game, "Настройки")
	assert(game.result_panel.entrance == entrance and game.result_panel.modulate == Color.WHITE)
	var music := game.result_buttons.find_child("Music", true, false) as HSlider
	var effects := game.result_buttons.find_child("Effects", true, false) as HSlider
	assert(music != null and effects != null)
	for viewport in [Vector2i(320, 568), Vector2i(405, 820), Vector2i(1280, 720)]:
		root.size = viewport
		await wait_frames()
		check_fit(music)
		check_fit(effects)
		check_fit(game.result_buttons)
	music.value = 25
	effects.value = 0
	await pause_action(game, "К паузе")
	assert(game.result_buttons.get_child(-1).text == "Настройки")
	assert(Progress.volume(Progress.MUSIC_VOLUME) == 25 and Progress.volume(Progress.EFFECTS_VOLUME) == 0)
	assert(AudioServer.is_bus_mute(AudioServer.get_bus_index(Soundtrack.EFFECTS)))
	assert(is_equal_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(Soundtrack.MUSIC)), 0.25))
	assert(paused and time == game.time_left and belt == game.belt_clock)
	assert(Soundtrack.player.stream == track and Soundtrack.player.playing)
	await pause_action(game, "Продолжить")
	assert(not paused and current_scene == game and game.time_left < time)
	print("PASS пауза, громкость двух каналов, возврат к раунду без потери времени")


func run() -> void:
	check_speed()
	await calendar()
	await pause_audio()
	Soundtrack.player.stop()
	UI.click_player.stop()
	unload_current_scene()
	for i in 15:
		OS.delay_msec(15)
		await process_frame
	quit()
