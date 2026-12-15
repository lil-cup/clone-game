extends SceneTree

func _initialize() -> void:
	run.call_deferred()

var errors := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		errors += 1

func tap(point: Vector2) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		root.push_input(click, true)


func check_music(game: Game) -> void:
	var music: AudioStreamPlayer = root.get_node("Soundtrack")
	check(music.playing and not music.stream_paused and music.can_process(),
			"Музыка остановилась на уровне %d" % (Game.level_index + 1))


func run() -> void:
	root.size = Vector2i(405, 820)
	Progress.test_config = ConfigFile.new()
	Game.level_index = 0
	var game: Game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	for frame in 8:
		await process_frame
	var guide = game.tutorial
	check_music(game)
	check(paused and guide.bubble.visible, "Нет первого шага")
	check(guide.bubble.position.y >= game.header.get_global_rect().end.y, "Плашка закрывает шапку")
	for viewport_size in [Vector2i(320, 568), Vector2i(390, 844), Vector2i(1280, 720), Vector2i(405, 820)]:
		root.size = viewport_size
		for frame in 6:
			await process_frame
		var card: Rect2 = guide.bubble.get_rect()
		check(card.end.y < game.booster_bar.global_position.y, "Плашка закрывает бустеры")
		check(not card.intersects(guide.focus), "Подсказка закрывает картинку %s" % viewport_size)
		check(card.position.y > game.header.get_global_rect().end.y, "Шапка перекрыта")
		check(card.position.x >= 0 and card.end.x <= guide.size.x, "Плашка шире экрана")
	check(not guide.bubble.get_rect().intersects(guide.focus), "Подсказка закрывает картинку")
	tap(guide.bubble.next.get_global_rect().get_center())
	check(not paused and guide.target != null, "Нет подходящей панды")
	var panda: Shooter = guide.target
	for frame in 6:
		await process_frame
	check(not guide.bubble.get_rect().has_point(guide.hand.position), "Рука под плашкой")
	tap(game.camera.unproject_position(panda.position))
	check(guide.target == null, "Рука осталась после отправки")
	game.show_pause()
	for frame in 8:
		await process_frame
	check(not guide.visible, "Подсказка поверх паузы")
	game.resume()
	for frame in 8:
		await process_frame
	check(guide.visible, "Обучение не вернулось")
	if game.entering.has(panda):
		game.entering[panda].kill()
	game.entering.erase(panda)
	game.pending.erase(panda)
	game.finish_lap(panda)
	await create_timer(0.5).timeout
	for frame in 8:
		await process_frame
	check_music(game)
	check(paused and not guide.bubble.get_rect().intersects(guide.focus), "Резерв перекрыт")
	tap(guide.bubble.next.get_global_rect().get_center())
	check(not paused and guide.target == panda, "Нет повторной отправки")
	tap(game.camera.unproject_position(panda.position))
	check(guide.target == null, "Рука над пустым слотом")
	guide.skip()
	check(not paused and not guide.visible, "Пропуск оставил паузу")
	check(Progress.read("guide_skip") == 1, "Пропуск не сохранён")
	var profile := Progress.test_config
	Tutorial.begin_replay()
	check(Progress.read("guide_skip") == 0, "Пропуск перенесён в тренировку")
	Tutorial.end_replay()
	check(Progress.test_config == profile, "Не восстановлен профиль")
	root.get_node("Soundtrack").stop()
	game.free()
	Progress.test_config = ConfigFile.new()
	Game.level_index = 2
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var gift := game.hud.get_child(-1) as CardScreen
	check_music(game)
	check(gift != null and paused, "Нет подарка")
	gift.on_ok.call()
	gift.free()
	for frame in 8:
		await process_frame
	guide = game.tutorial
	check_music(game)
	check(paused and guide.hit_area.visible, "Нет обучения бустеру")
	check(guide.hit_area.get_rect().has_point(game.booster_bar.center_of("slot")), "Цель бустера смещена")
	var amount := Progress.boosters("slot")
	tap(game.booster_bar.center_of("slot"))
	check(not paused and game.belt_limit == 6 and Progress.boosters("slot") == amount - 1, "Ошибка расхода подарка")
	root.get_node("Soundtrack").stop()
	game.free()
	Progress.test_config = ConfigFile.new()
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	for index in [1, 3, 4]:
		Game.level_index = index
		game = load("res://scenes/game.tscn").instantiate()
		root.add_child(game)
		for frame in 6:
			await process_frame
		check_music(game)
		check(paused, "Нет знакомства с механикой")
		if index == 1:
			var track: AudioStreamPlayer = root.get_node("Soundtrack")
			var position := track.get_playback_position()
			await create_timer(0.25).timeout
			check(track.get_playback_position() > position, "Музыка не идёт во время окна «Новинка!»")
		if index == 4:
			game.tutorial.advance()
		else:
			var novelty := game.hud.get_child(-1) as NoveltyScreen
			novelty.close()
		check_music(game)
		check(not paused, "Механика оставила игру на паузе")
		root.get_node("Soundtrack").stop()
		game.free()
	for index in Level.count():
		if Level.time_limit_for(index) > 0:
			Game.level_index = index
			break
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	var seconds := game.time_left
	for frame in 8:
		await process_frame
	check_music(game)
	check(seconds > 0 and paused and seconds == game.time_left, "Таймер идёт на обучении")
	game.tutorial.advance()
	check(not paused, "Таймер остался на паузе")
	game.show_result(true)
	check_music(game)
	root.get_node("Soundtrack").stop()
	game.free()
	await create_timer(0.15).timeout
	if errors == 0:
		print("PASS tutorial")
	quit(errors)
