class_name Game
extends Node3D

const Wallpaper := preload("res://scripts/wallpaper.gd")

const MAX_ON_BELT := 5
const FIELD := 18.0          # сторона поля в мире — одна на всех уровнях, мельчают только блоки
const SPEED := 14.0          # единиц мира в секунду
const ENDGAME_SHOOTERS := 5  # колонки и слоты пусты, а на ленте столько или меньше — лента ускоряется
const ENDGAME_BOOST := 2.0
const ACCELERATION := 6.0    # насколько быстро лента разгоняется (клеток/с за секунду)
const SPACING := 2.6         # расстояние между стрелками на ленте
const MOVE_TIME := 0.3
const COLUMN_STEP := Vector2(4.6, 3.6)
const SLOT_STEP := 4.0
const BIG := 1.75            # пушки в колонках и слотах крупнее, чем на ленте
const BELT_SCALE := 1.2      # размер пушки на ленте
const CAMERA_TILT := 62.0    # угол камеры к полу в градусах: 90 — строго сверху, меньше — видны бока блоков
const BOARD_COLOR := Color("2a2942")
const SLOT_COLOR := Color("2a2942")
const HUD_TEXT := Color.WHITE
const HIDDEN_FROM := 1       # уровень (с нуля), где впервые появляются скрытые стрелки
const BOOSTERS_FROM := 2     # с какого уровня (с нуля) видна панель бустеров
const MOBILE_FRAGMENT_LIMIT := 4
const WEB_3D_WIDTH := 560.0  # сколько точек по ширине рисуется 3D в браузере (см. fit_3d_resolution)

static var level_index := 0

@export var grid: Board
@export var conveyor: Conveyor
@export var camera: Camera3D

var level: Level
var columns: Array[Array] = []
var slots: Array = []
var pending: Array[Shooter] = []
var belt: Array[Shooter] = []
var entering: Dictionary[Shooter, Tween] = {}
var last_entry := -100.0
var belt_clock := 0.0  # игровое время ленты: интервал между въездами считаем по нему, а не по часам
var reserved_entries := 0  # следующие пушки связки уже получили место у въезда
var finished := false
var time_left := 0.0
var time_label: Label
var board_cleared := false
var blocks_remaining := 0
var reward_claimed := false
var belt_speed := SPEED
var speed_boost_available := false
var speed_boost_active := false
var motion_debt := 0.0
var frame_time := 1.0 / 60.0  # сглаженное время кадра для движения ленты (см. steady_delta)
var link_cylinder: CylinderMesh
var link_sphere: SphereMesh
var links: Array[Dictionary] = []  # дуги между соседними пушками связки
var materials := {}
var bullet_mesh := SphereMesh.new()
class ShotEffect extends MeshInstance3D:
	var age: float
	var origin: Vector3
	var target: Vector3
	var cell: Vector2i
	var color: Color

const BULLET_TIME := 0.12
const FRAGMENT_TIME := 0.25
const HIT_SOUND_INTERVAL := 0.045
var bullet_pool: Array[ShotEffect] = []
var piece_pool: Array[ShotEffect] = []
var flying_bullets: Array[ShotEffect] = []
var flying_fragments: Array[ShotEffect] = []
var hit_sound_cooldown := 0.0
var mobile_web := OS.has_feature("web_android") or OS.has_feature("web_ios")
var mobile_render_width := WEB_3D_WIDTH
var slow_frames_time := 0.0
const PERF_PHASES := ["Начало", "До 5, лента пустая", "До 5, панды едут"]
var perf_phase := -1
var perf_previous_tick := 0
var perf_wall_peak := 0.0
var perf_min_step := INF
var perf_max_step := 0.0
var perf_window_scores: Dictionary[int, float] = {}
var perf_elapsed := 0.0
var perf_frames := 0
var perf_slow_frames := 0
var perf_peak := 0.0
var perf_cpu_usec := 0
var perf_samples: Dictionary[int, String] = {}
var piece_mesh: ArrayMesh
var launch_sound: AudioStreamPlayer
var pop_sound: AudioStreamPlayer
var win_sound: AudioStreamPlayer
var fail_sound: AudioStreamPlayer

var hud: CanvasLayer
var tutorial: Tutorial  # только на первом уровне, пока он не пройден
var booster_bar: BoosterBar
var picking := false  # включён бустер «любой стрелок»: ждём, кого выберут
var belt_limit := MAX_ON_BELT  # бустер добавляет к нему место
var belt_label: Label
var belt_badge: Control
var belt_badge_tween: Tween
var coins_label: Label
var result_panel: Control
var result_title: Label
var result_text: Label
var result_buttons: VBoxContainer


func _ready() -> void:
	speed_boost_available = Progress.can_use_speed_boost()
	speed_boost_active = Progress.speed_boost_enabled()
	belt_speed = SPEED * ENDGAME_BOOST if speed_boost_active else SPEED
	level = Level.load_map(level_index)
	blocks_remaining = level.blocks_left()
	level.cache_lane_fronts()
	time_left = Level.time_limit_for(level_index)
	bullet_mesh.radius = 0.25
	bullet_mesh.height = 0.5
	bullet_mesh.radial_segments = 8 if mobile_web else 12
	bullet_mesh.rings = 4 if mobile_web else 6
	piece_mesh = RoundedBox.make(grid.BLOCK_SIZE, grid.BLOCK_RADIUS, 1)
	# Ограничиваем ширину 3D только на телефонах, на компьютере оставляем полное разрешение.
	if mobile_web:
		fit_3d_resolution()
		get_window().size_changed.connect(fit_3d_resolution)
	elif not OS.has_feature("mobile"):
		# На ПК сглаживаем контуры сильнее, сохраняя разрешение и геометрию модели.
		get_viewport().msaa_3d = Viewport.MSAA_4X
	slots.resize(Level.SLOTS)
	grid.build_level(level, FIELD)
	conveyor.build(FIELD, level.size)
	make_board_visuals()
	make_wallpaper()
	make_hud()
	make_sounds()

	var data := level.attempt_columns()
	for c in data.size():
		columns.append([])
	var groups := {}
	for c in columns.size():
		for item in data[c]:
			var s := Shooter.new()
			add_child(s)
			s.scale = Vector3.ONE * BIG
			s.setup(item.color, item.ammo)
			s.rotation.y = PI  # мордой к игроку
			s.face_player(true, false)
			s.hideable = item.hide
			s.column = c
			columns[c].append(s)
			if item.has("pair"):
				if not groups.has(item.pair):
					groups[item.pair] = []
				groups[item.pair].append(s)
	for group: Array in groups.values():
		for i in group.size():
			var member: Shooter = group[i]
			member.link_order = i
			member.linked.assign(group.filter(func(other): return other != member))
		for i in range(1, group.size()):
			link(group[i - 1], group[i])
	get_viewport().size_changed.connect(fit_camera)
	fit_camera()
	update_links()
	update_belt_label()

	if level_index == 0 and Progress.completed() == 0:
		tutorial = Tutorial.make(self, hud)
		hud.add_child(tutorial)
		tutorial.start()
	# Уровень, где впервые появляются скрытые стрелки: сначала объясняем, игра ждёт.
	if level_index == HIDDEN_FROM and Progress.completed() <= HIDDEN_FROM:
		get_tree().paused = true
		hud.add_child(NoveltyScreen.make("Эта пушка скрывает свой цвет!\nОна откроется, когда выйдет вперёд",
				NoveltyScreen.HIDDEN, func(): get_tree().paused = false))
	if level_index == Level.LINKS_FROM and Progress.completed() <= Level.LINKS_FROM:
		get_tree().paused = true
		hud.add_child(NoveltyScreen.make("Связанные пушки едут на ленту вместе!\nОбе должны стоять впереди",
				NoveltyScreen.LINKED, func(): get_tree().paused = false))
	# Новый бустер дарим один раз, а потом показываем, как им пользоваться (игра ждёт).
	var gift := booster_bar.next_gift() if booster_bar else ""
	if gift != "":
		get_tree().paused = true
		hud.add_child(CardScreen.booster_gift(gift, func():
			Progress.take_booster_gift(gift)
			booster_bar.refresh()
			if not tutorial:
				tutorial = Tutorial.make(self, hud)
				hud.add_child(tutorial)
			tutorial.booster_hint(booster_bar, gift)))


func _process(delta: float) -> void:
	var profile_frame := Progress.test_config != null and not finished
	var started := Time.get_ticks_usec() if profile_frame else 0
	var movement := update_gameplay(delta)
	if profile_frame and not finished:
		var wall := (started - perf_previous_tick) / 1000000.0 if perf_previous_tick > 0 else delta
		perf_previous_tick = started
		sample_performance(delta, Time.get_ticks_usec() - started, wall, movement)


func update_gameplay(delta: float) -> float:
	if mobile_web and not finished:
		adjust_mobile_resolution(delta)
	update_shot_effects(delta)
	if finished:
		update_links()
		return 0.0
	if time_label and not board_cleared:
		time_left = maxf(0.0, time_left - delta)
		update_time_label()
		if time_left == 0.0:
			show_result(false, "Время вышло")
			return 0.0
	delta = steady_delta(delta)
	belt_clock += delta
	belt_speed = move_toward(belt_speed, target_belt_speed(), ACCELERATION * delta)
	conveyor.scroll(belt_speed * delta)
	try_enter()
	for s in belt.duplicate():
		move_on_belt(s, delta)
	update_links()
	update_belt_label()
	return delta


# Keep one baseline and the window with the longest observed frame gap for each endgame case.
func sample_performance(delta: float, cpu_usec: int, wall: float, movement: float) -> void:
	var phase := 0
	if endgame():
		phase = 1 if on_belt_count() == 0 else 2
	if phase != perf_phase:
		perf_phase = phase
		reset_perf_window()
	if phase == 0 and perf_samples.has(0):
		return
	perf_elapsed += delta
	perf_frames += 1
	perf_slow_frames += int(wall > 0.025)
	perf_wall_peak = maxf(perf_wall_peak, wall)
	perf_min_step = minf(perf_min_step, movement)
	perf_max_step = maxf(perf_max_step, movement)
	perf_peak = maxf(perf_peak, delta)
	perf_cpu_usec += cpu_usec
	if perf_elapsed < 2.0:
		return
	if perf_wall_peak <= perf_window_scores.get(phase, 0.0):
		reset_perf_window()
		return
	perf_window_scores[phase] = perf_wall_peak
	perf_samples[phase] = (
		"%.1f мс/кадр · пик движка %.1f\n"
		+ "Пауза кадров %.1f мс · >25 мс: %d/%d\n"
		+ "Шаг движения %.1f–%.1f мс\n"
		+ "Логика %.2f мс · лента ×%.2f · 3D %.0f%%\n"
		+ "Узлы %d · твины %d · отрисовки %d\n"
		+ "Кубики %d · эффекты %d · в пуле %d"
	) % [
		perf_elapsed * 1000.0 / perf_frames, perf_peak * 1000.0, perf_wall_peak * 1000.0, perf_slow_frames, perf_frames,
		perf_min_step * 1000.0, perf_max_step * 1000.0,
		perf_cpu_usec / (1000.0 * perf_frames), belt_speed / SPEED, get_viewport().scaling_3d_scale * 100.0,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), get_tree().get_processed_tweens().size(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		blocks_remaining, flying_bullets.size() + flying_fragments.size(), bullet_pool.size() + piece_pool.size(),
	]
	reset_perf_window()


func reset_perf_window() -> void:
	perf_elapsed = 0.0
	perf_frames = 0
	perf_slow_frames = 0
	perf_peak = 0.0
	perf_wall_peak = 0.0
	perf_min_step = INF
	perf_max_step = 0.0
	perf_cpu_usec = 0


# В браузере кадры выводятся ровно, но delta между ними скачет (12, 21, 16 мс…): время
# меряется не по моменту показа кадра. Пушки на быстрой ленте проезжали то больше, то меньше
# и дёргались при нормальном FPS. Берём среднее время кадра, а настоящий delta — только
# при явном подвисании, чтобы лента не отставала от часов.
func steady_delta(delta: float) -> float:
	var hitch := delta > frame_time * 1.8
	frame_time = lerpf(frame_time, minf(delta, 0.1), 0.05)
	if not mobile_web:
		return delta if hitch else frame_time
	# Распределяем отставание по нескольким кадрам, чтобы панды не рыскали рывками.
	if delta > 0.12:
		motion_debt = 0.0
		return frame_time
	var movement := clampf(frame_time + motion_debt * 0.22, frame_time * 0.8, frame_time * 1.28)
	motion_debt = clampf(motion_debt + delta - movement, -frame_time * 2.0, frame_time * 2.0)
	return movement


# На айфоне (экран 1170 точек в ширину) 3D в 75% разрешения видеокарта не успевала
# дорисовывать: FPS ровные 60, а пушки на ленте ехали рывками — часть кадров не доходила
# до экрана. Для мобильного браузера держим меньшую ширину 3D-буфера,
# интерфейс и текст рисуются в полном разрешении.
func fit_3d_resolution() -> void:
	get_viewport().scaling_3d_scale = clampf(mobile_render_width / maxf(get_window().size.x, 1.0), 0.3, 1.0)


func adjust_mobile_resolution(delta: float) -> void:
	# Единичное подвисание и возвращение из фона не меняют разрешение.
	if delta > 0.024 and delta < 0.12:
		slow_frames_time += delta
	else:
		slow_frames_time = maxf(0.0, slow_frames_time - delta * 2.0)
	if slow_frames_time >= 0.8 and mobile_render_width > 480.0:
		mobile_render_width = maxf(480.0, mobile_render_width - 80.0)
		slow_frames_time = 0.0
		fit_3d_resolution()


func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var point := screen_to_world(event.position)
		if picking:
			var any := pick_in_columns(point)
			if any:
				UI.play_click(self)
				pick_any(any)
			return
		var s := pick(point)
		if s:
			UI.play_click(self)
			send_to_belt(s)


# ---------- Выбор и очередь ----------

func pick(point: Vector3) -> Shooter:
	var candidates: Array = []
	for col in columns:
		if not col.is_empty():
			candidates.append(col[0])
	for s in slots:
		if s and s.state == Shooter.State.IN_SLOT:
			candidates.append(s)
	for s: Shooter in candidates:
		var p := s.position
		if absf(p.x - point.x) < 1.8 and absf(p.z - point.z) < 1.8:
			return s
	return null


# Любой стрелок в колонках, не только передний (для бустера).
func pick_in_columns(point: Vector3) -> Shooter:
	for col in columns:
		for s: Shooter in col:
			if s.visible and absf(s.position.x - point.x) < 1.8 and absf(s.position.z - point.z) < 1.8:
				return s
	return null


func send_to_belt(s: Shooter) -> void:
	var group: Array[Shooter] = [s]
	group.append_array(s.linked)
	if group.size() == 3:
		# Средняя пушка остаётся средней, даже если нажали на неё.
		group.remove_at(0)
		group.insert(s.link_order, s)
		if s.link_order == 2:
			group.reverse()
	if not group.all(func(member): return can_go(member, group)):
		for member in group:
			member.wiggle()
		return
	if on_belt_count() + group.size() > belt_limit:
		flash(belt_badge)
		return
	for one in group:
		launch(one)
	if tutorial:
		tutorial.shooter_sent(s)
		if on_belt_count() >= belt_limit:
			tutorial.belt_full()


func can_go(s: Shooter, group: Array[Shooter]) -> bool:
	if s.state == Shooter.State.IN_SLOT:
		return true
	if s.state != Shooter.State.IN_COLUMN:
		return false
	for member: Shooter in columns[s.column]:
		if member == s:
			return true
		if not group.has(member):
			return false
	return false


func launch(s: Shooter) -> void:
	if s.state == Shooter.State.IN_COLUMN:
		s.show()
		# Бустером можно взять и скрытого из глубины колонки — он сразу открывается.
		s.set_hidden(false, false)
		s.set_dimmed(false)
		columns[s.column].erase(s)
		s.column = -1
		layout_columns(true)
	else:
		slots[s.slot] = null
		s.slot = -1
		compact_slots()
	s.state = Shooter.State.WAITING
	s.hop()
	pending.append(s)
	launch_sound.play()
	layout_pending()


func try_enter() -> void:
	if pending.is_empty():
		return
	var now := belt_clock
	if now - last_entry < SPACING / belt_speed:
		return
	var s: Shooter = pending.front()
	# Оставляем место сразу всей связке, чтобы между пушками никто не вклинился.
	if reserved_entries == 0:
		var group_size := 1
		while group_size < pending.size() and s.linked.has(pending[group_size]):
			group_size += 1
		var room := (SPACING + belt_speed * MOVE_TIME) * group_size
		for b in belt:
			if b.distance > conveyor.length - room and starts_another_lap(b):
				return
		reserved_entries = group_size
	reserved_entries -= 1

	pending.pop_front()
	last_entry = now
	s.state = Shooter.State.MOVING
	layout_pending()

	var t := move(s, conveyor.point(0.0))
	entering[s] = t
	t.parallel().tween_property(s, "rotation:y", nearest_turn(s.rotation.y, rotation_towards(conveyor.inward(0.0))), MOVE_TIME)
	s.face_player(false)
	t.parallel().tween_property(s, "scale", Vector3.ONE * BELT_SCALE, MOVE_TIME)
	t.tween_callback(func():
		entering.erase(s)
		s.state = Shooter.State.ON_BELT
		s.distance = 0.0
		s.last_lane = Vector2i(-1, -1)
		belt.append(s))


# Передний стрелок первой непустой колонки.
func first_in_columns() -> Shooter:
	for col in columns:
		if not col.is_empty():
			return col[0]
	return null


func columns_empty() -> bool:
	return columns.all(func(col): return col.is_empty())


# Ускоряем ленту, когда на всём уровне осталось не больше пяти пушек.
func endgame() -> bool:
	var remaining := on_belt_count() + slots.size() - slots.count(null)
	for col in columns:
		remaining += col.size()
	return remaining <= ENDGAME_SHOOTERS



func target_belt_speed() -> float:
	return SPEED * ENDGAME_BOOST if speed_boost_active or endgame() else SPEED


# Обновляется и в _process, и отдельно: на паузе (подарок, обучение) _process стоит.
func update_belt_label() -> void:
	var value := "%d/%d" % [on_belt_count(), belt_limit]
	if belt_label.text != value:
		belt_label.text = value


func on_belt_count() -> int:
	return pending.size() + entering.size() + belt.size()


# ---------- Лента и стрельба ----------

func move_on_belt(s: Shooter, delta: float) -> void:
	# Мог исчезнуть в этом же кадре вместе с напарником.
	if s.state != Shooter.State.ON_BELT:
		return
	# Двигаемся маленькими шагами, чтобы не пропустить полосу при подлагивании.
	var left := belt_speed * delta
	while left > 0.0:
		var step := minf(left, 0.5)
		left -= step
		s.distance += step
		if s.distance >= conveyor.length:
			# Напарница уже ушла в слот — едем за ней, а не на новый круг: иначе пара разорвана,
			# ту, что в слоте, не отправить без напарницы, и уровень застревал навсегда.
			if starts_another_lap(s):
				s.distance -= conveyor.length  # последние стрелки — едет ещё круг, а не в слот
			else:
				finish_lap(s)
				return
		var lane: Vector2i = conveyor.lane_at(s.distance)
		if lane != s.last_lane:
			s.last_lane = lane
			if lane.x >= 0 and shoot(s, lane):
				return
	s.position = conveyor.point(s.distance)
	s.rotation.y = rotation_towards(conveyor.inward(s.distance))


# Возвращает true, если стрелок исчез с ленты.
func shoot(s: Shooter, lane: Vector2i) -> bool:
	if s.ammo <= 0:
		return false  # пустой из пары просто едет за напарником
	var cell := level.first_block(lane.x, lane.y)
	if cell.x < 0 or level.get_cell(cell.x, cell.y) != s.color:
		return false

	level.remove(cell)
	blocks_remaining -= 1
	s.ammo -= 1
	s.update_label()
	fire_projectile(s, cell)

	if blocks_remaining == 0:
		board_cleared = true
		# false: таймер стоит, пока игра на паузе.
		get_tree().create_timer(0.8, false).timeout.connect(show_result.bind(true))

	if s.ammo > 0 or s.linked.any(func(member): return member.ammo > 0):
		return false
	var group := s.linked.duplicate()
	group.append(s)
	unlink(s)
	for member in group:
		vanish(member)
	return true


# Стрелок отстрелялся: убираем его отовсюду, где он мог быть, и он сжимается в точку.
func vanish(s: Shooter) -> void:
	belt.erase(s)
	if pending.has(s):
		pending.erase(s)
		reserved_entries = 0
		layout_pending()
	if entering.has(s):
		# Напарница может отстреляться, пока эта пушка ещё въезжает.
		entering[s].kill()
		entering.erase(s)
	if s.slot >= 0:
		slots[s.slot] = null
		s.slot = -1
		compact_slots()
	s.state = Shooter.State.MOVING
	var t := create_tween()
	t.tween_property(s, "scale", Vector3.ZERO, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(s.queue_free)


# Если все оставшиеся пушки помещаются на стандартную ленту, можно добить поле
# без повторной отправки пушек из слотов. Напарника в слоте всё равно нужно догнать.
func starts_another_lap(s: Shooter) -> bool:
	return columns_empty() and endgame() and not partner_parked(s)


func partner_parked(s: Shooter) -> bool:
	return s.linked.any(func(member): return member.slot >= 0)


func finish_lap(s: Shooter) -> void:
	belt.erase(s)
	var i := slots.find(null)
	if i == -1:
		show_result(false)
		return
	slots[i] = s
	s.slot = i
	s.state = Shooter.State.MOVING
	var t := move(s, slot_position(i))
	t.parallel().tween_property(s, "rotation:y", nearest_turn(s.rotation.y, PI), MOVE_TIME)
	s.face_player(true)
	t.parallel().tween_property(s, "scale", Vector3.ONE * BIG, MOVE_TIME)
	t.tween_callback(func():
		s.state = Shooter.State.IN_SLOT
		if tutorial:
			tutorial.landed_in_slot(s))


func fire_projectile(s: Shooter, cell: Vector2i) -> void:
	var bullet := take_effect(bullet_pool, bullet_mesh)
	bullet.cell = cell
	bullet.color = Level.COLORS[s.color]
	bullet.origin = s.muzzle_position()
	bullet.target = grid.cell_to_world(cell)
	bullet.material_override = color_material(bullet.color.lightened(0.3))
	bullet.position = bullet.origin
	bullet.scale = Vector3.ONE
	flying_bullets.append(bullet)


func pop_effect(pos: Vector3, color: Color) -> void:
	if mobile_web and flying_fragments.size() >= MOBILE_FRAGMENT_LIMIT:
		return
	var piece := take_effect(piece_pool, piece_mesh)
	piece.material_override = color_material(color)
	piece.origin = pos
	piece.position = pos
	piece.scale = grid.scale
	flying_fragments.append(piece)


func update_shot_effects(delta: float) -> void:
	hit_sound_cooldown = maxf(0.0, hit_sound_cooldown - delta)
	for i in range(flying_fragments.size() - 1, -1, -1):
		var piece := flying_fragments[i]
		piece.age += delta
		if piece.age >= FRAGMENT_TIME:
			release_effect(flying_fragments, piece_pool, i)
		else:
			var progress := piece.age / FRAGMENT_TIME
			piece.scale = grid.scale * (1.0 - progress)
			piece.position.y = piece.origin.y + 1.5 * progress

	var hit := false
	for i in range(flying_bullets.size() - 1, -1, -1):
		var bullet := flying_bullets[i]
		bullet.age += delta
		if bullet.age >= BULLET_TIME:
			grid.remove_block(bullet.cell)
			pop_effect(bullet.target, bullet.color)
			release_effect(flying_bullets, bullet_pool, i)
			hit = true
		else:
			bullet.position = bullet.origin.lerp(bullet.target, bullet.age / BULLET_TIME)
	if hit and hit_sound_cooldown == 0.0:
		pop_sound.play()
		hit_sound_cooldown = HIT_SOUND_INTERVAL


# Объекты эффектов возвращаются в запас вместе с их состоянием анимации.
func take_effect(pool: Array[ShotEffect], mesh: Mesh) -> ShotEffect:
	var node: ShotEffect = pool.pop_back() if not pool.is_empty() else null
	if not node:
		node = ShotEffect.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	node.age = 0.0
	node.show()
	return node


func release_effect(active: Array[ShotEffect], pool: Array[ShotEffect], index: int) -> void:
	var node := active[index]
	var last: ShotEffect = active.pop_back()
	if index < active.size():
		active[index] = last
	node.hide()
	pool.append(node)


# ---------- Связанные стрелки ----------

const LINK_SEGMENTS := 4  # из скольких кусков собрана дуга (половина — цвета одного стрелка)


# Между соседними пушками связки рисуем дугу от макушки до макушки.
func link(a: Shooter, b: Shooter) -> void:
	# Куски дуги — цилиндры, на стыках шарики, чтобы изгиб был гладким. Меши общие на всех,
	# каждый кадр меняется только масштаб: пересобирать меш на каждом шаге ленты дорого
	# (раньше из-за этого на уровнях с парами подлагивало).
	if not link_cylinder:
		link_cylinder = CylinderMesh.new()
		link_cylinder.top_radius = 1.0
		link_cylinder.bottom_radius = 1.0
		link_cylinder.height = 1.0
		link_cylinder.radial_segments = 16
		link_cylinder.rings = 1
		link_cylinder.cap_top = false
		link_cylinder.cap_bottom = false
		link_sphere = SphereMesh.new()
		link_sphere.radius = 1.0
		link_sphere.height = 2.0
		link_sphere.radial_segments = 16
		link_sphere.rings = 8
	var parts: Array[MeshInstance3D] = []
	var joints: Array[MeshInstance3D] = []
	for i in LINK_SEGMENTS:
		var owner := a if i < LINK_SEGMENTS / 2 else b
		parts.append(link_piece(link_cylinder, owner))
	# Шарики только на внутренних стыках: концы дуги и так спрятаны в пандах.
	for i in range(1, LINK_SEGMENTS):
		var owner := a if i <= LINK_SEGMENTS / 2 else b
		joints.append(link_piece(link_sphere, owner))
	links.append({"a": a, "b": b, "parts": parts, "joints": joints})


func link_piece(mesh: Mesh, owner: Shooter) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = tube_material(owner.color)
	add_child(piece)
	return piece


# Немного светлее стрелка и с бликом, чтобы дуга читалась поверх корпуса.
func tube_material(color: String) -> StandardMaterial3D:
	var key := "tube_" + color
	if not materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Level.COLORS[color].lightened(0.24)
		mat.roughness = 0.25
		mat.metallic_specular = 0.4
		materials[key] = mat
	return materials[key]


func unlink(s: Shooter) -> void:
	var group := s.linked.duplicate()
	group.append(s)
	for member in group:
		member.linked.clear()
	for l in links.duplicate():
		if group.has(l.a):
			links.erase(l)
			for part: MeshInstance3D in l.parts + l.joints:
				var t := part.create_tween()
				t.tween_property(part, "scale", Vector3.ZERO, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
				t.tween_callback(part.queue_free)


# Дуга — кривая Безье от макушки одного стрелка через точку повыше к макушке другого.
# Стрелки двигаются (и меняют размер: на ленте они мельче) — дуга следует за ними.
func update_links() -> void:
	for l in links:
		var a: Shooter = l.a
		var b: Shooter = l.b
		var shown := a.visible and b.visible
		if l.get("shown", true) != shown:
			l.shown = shown
			for piece: MeshInstance3D in l.parts + l.joints:
				piece.visible = shown
		if not shown or (l.get("last_a") == a.transform and l.get("last_b") == b.transform):
			continue
		l.last_a = a.transform
		l.last_b = b.transform
		var size := (a.scale.x + b.scale.x) / 2.0
		var from := a.position + Vector3(0, 1.05 * a.scale.x, 0)
		var to := b.position + Vector3(0, 1.05 * b.scale.x, 0)
		var top := (from + to) / 2.0 + Vector3(0, 0.45 * size, 0)
		var radius := 0.18 * size
		var points: Array[Vector3] = []
		for i in LINK_SEGMENTS + 1:
			var t := float(i) / LINK_SEGMENTS
			points.append(from.lerp(top, t).lerp(top.lerp(to, t), t))
		for i in LINK_SEGMENTS:
			place_tube(l.parts[i], points[i], points[i + 1], radius)
		for i in range(1, LINK_SEGMENTS):
			l.joints[i - 1].transform = Transform3D(Basis.from_scale(Vector3.ONE * radius), points[i])


# Цилиндр от p до q: единичный меш, растянутый по длине и толщине.
func place_tube(part: MeshInstance3D, p: Vector3, q: Vector3, radius: float) -> void:
	var dir := q - p
	var length := dir.length()
	if length < 0.001:
		return
	var y := dir / length
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	part.transform = Transform3D(Basis(x * radius, y * length, x.cross(y) * radius), (p + q) / 2.0)


# ---------- Раскладка ----------

func bottom_edge() -> float:
	return conveyor.center + conveyor.road_width / 2.0


func slot_position(i: int) -> Vector3:
	return Vector3((i - (slots.size() - 1) / 2.0) * SLOT_STEP, 0, bottom_edge() + 5.5)


# Сдвигает стрелков в слотах влево, чтобы свободные места всегда были справа.
func compact_slots() -> void:
	var taken := slots.filter(func(s): return s != null)
	for i in slots.size():
		var s: Shooter = taken[i] if i < taken.size() else null
		slots[i] = s
		if s and s.slot != i:
			s.slot = i
			move(s, slot_position(i))


func column_position(c: int, tier: int) -> Vector3:
	return Vector3((c - (columns.size() - 1) / 2.0) * COLUMN_STEP.x, 0, bottom_edge() + 10.7 + tier * COLUMN_STEP.y)


func layout_columns(animated: bool) -> void:
	var visible_bottom := get_viewport().get_visible_rect().end.y
	for c in columns.size():
		for tier in columns[c].size():
			var s: Shooter = columns[c][tier]
			var target := column_position(c, tier)
			# Оставляем даже частично видимую пушку у нижнего края окна.
			var top := to_global(target + Vector3(0, 1.7 * BIG, -BIG))
			s.visible = camera.unproject_position(top).y <= visible_bottom
			if not s.visible:
				s.position = target
				continue
			s.set_dimmed(tier > 0)
			# Связанных не прячем: игрок должен видеть, кого тянет за собой пара.
			s.set_hidden(s.hideable and tier > 0 and s.linked.is_empty(), animated)
			if animated and not s.position.is_equal_approx(target):
				move(s, target)
			else:
				s.position = target


# Ожидающие въезда стоят стопкой под точкой въезда.
func layout_pending() -> void:
	for i in pending.size():
		move(pending[i], conveyor.point(0.0) * Vector3(1, 0, 1) + Vector3(0, 0, 3.0 * (i + 1)))


func move(s: Shooter, to: Vector3) -> Tween:
	var t := create_tween()
	t.tween_property(s, "position", to, MOVE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return t


# Тот же угол, что target, но ближайший к from — чтобы поворот шёл коротким путём, а не через полкруга.
func nearest_turn(from: float, target: float) -> float:
	return from + wrapf(target - from, -PI, PI)


func rotation_towards(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


# ---------- Звуки ----------

# Звуки синтезирует tools/make_sounds.py.
func make_sounds() -> void:
	launch_sound = make_player(load("res://sounds/launch.wav"), 2)
	launch_sound.volume_db = -14.0
	# Несколько вариантов сухого «тика» и небольшой разброс высоты, чтобы очередь не звучала механически.
	var pops := AudioStreamRandomizer.new()
	for n in 4:
		pops.add_stream(n, load("res://sounds/pop_%d.wav" % (n + 1)))
	pops.random_pitch = 1.06
	pop_sound = make_player(pops, 8)
	pop_sound.volume_db = -12.0
	win_sound = make_player(load("res://sounds/win.wav"), 1)
	win_sound.volume_db = -10.0
	fail_sound = make_player(load("res://sounds/fail.wav"), 1)
	fail_sound.volume_db = -10.0


func make_player(stream: AudioStream, polyphony: int) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.max_polyphony = polyphony
	add_child(player)
	return player


# ---------- Оформление ----------

func make_board_visuals() -> void:
	var board := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(FIELD + 0.4, 0.2, FIELD + 0.4)
	board.mesh = box
	board.material_override = color_material(BOARD_COLOR)
	board.position.y = 0.05
	add_child(board)

	for i in slots.size():
		var slot := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(3.6, 0.1, 3.4)
		slot.mesh = plate
		slot.material_override = color_material(SLOT_COLOR)
		slot.position = slot_position(i)
		add_child(slot)


# Материалы кэшируются: выстрелов много, и создавать их каждый раз дорого (особенно в браузере).
func color_material(color: Color) -> StandardMaterial3D:
	if not materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		materials[color] = mat
	return materials[color]


func fit_camera() -> void:
	var view := get_viewport().get_visible_rect().size
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	# Над панелью бустеров оставляем место для первых трёх рядов пушек.
	var top := -bottom_edge() - 8.5
	var bottom := column_position(0, 2).z + 2.0
	var need_width := bottom_edge() * 2.0 + 2.0
	var need_height := bottom - top
	var play_height := view.y
	if booster_bar:
		play_height += booster_bar.offset_top - 16.0
	# На широком экране (браузер, компьютер) упираемся в высоту, на телефоне — в ширину.
	# Камера наклонена, поэтому глубина на экране сжимается в sin(угла) раз.
	var tilt := deg_to_rad(CAMERA_TILT)
	camera.rotation = Vector3(-tilt, 0, 0)
	camera.size = maxf(need_width, need_height * sin(tilt) * view.x / maxf(play_height, 1.0))
	var visible_depth := camera.size * view.y / view.x / sin(tilt)
	var center := Vector3(0, 0, top + visible_depth / 2.0)
	camera.position = center + camera.basis.z * 60.0
	place_belt_badge()
	layout_columns(false)


# Значок счётчика — над слотами, по центру, в масштабе поля.
func place_belt_badge() -> void:
	if belt_badge_tween:
		belt_badge_tween.kill()
	var a := camera.unproject_position(Vector3(0, 0, bottom_edge() + 0.2))
	var b := camera.unproject_position(Vector3(1, 0, bottom_edge() + 0.2))
	var size := Vector2(110, 64)
	belt_badge.size = size
	belt_badge.pivot_offset = size / 2.0
	belt_badge.scale = Vector2.ONE * (b.x - a.x) * 1.9 / size.y
	belt_badge.position = a - size / 2.0


func screen_to_world(screen: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	return origin + dir * (-origin.y / dir.y)


# ---------- Интерфейс ----------

func make_wallpaper() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var backdrop := Wallpaper.new()
	backdrop.muted = true
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.apply(Wallpaper.current_id())
	layer.add_child(backdrop)


func make_hud() -> void:
	hud = CanvasLayer.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS  # кнопки паузы работают, пока игра стоит
	add_child(hud)

	var header := VBoxContainer.new()
	header.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	header.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var top_inset := UI.web_safe_vertical(get_viewport(), "top") + UI.ios_web_header_spacing()
	header.position.y = 14 + top_inset
	header.add_theme_constant_override("separation", 0)
	hud.add_child(header)
	var title := UI.label("Уровень %d" % (level_index + 1), 40)
	title.add_theme_color_override("font_color", HUD_TEXT)
	header.add_child(title)
	var info := UI.label(level.name if level.difficulty == 0
			else "%s · %s" % [level.name, Level.DIFFICULTY_NAMES[level.difficulty].to_lower()], 24)
	info.add_theme_color_override("font_color", HUD_TEXT)
	info.modulate = Color(1, 1, 1, 0.7)
	header.add_child(info)
	if time_left > 0.0:
		time_label = UI.label("", 30)
		time_label.add_theme_color_override("font_outline_color", BOARD_COLOR)
		time_label.add_theme_constant_override("outline_size", 8)
		var timer_row := HBoxContainer.new()
		timer_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var timer_icon := TextureRect.new()
		timer_icon.texture = UI.TIMER_ICON
		timer_icon.custom_minimum_size = Vector2(30, 30)
		timer_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		timer_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		timer_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer_row.add_child(timer_icon)
		timer_row.add_child(time_label)
		header.add_child(timer_row)
		update_time_label()

	var center_y := UI.header_row_center(get_viewport())
	var pause_button := make_pause_button()
	pause_button.position.y = center_y - 40.0
	hud.add_child(pause_button)
	var coins_counter := make_coins_counter()
	hud.add_child(coins_counter)
	UI.center_header_counter(coins_counter, center_y)

	# Счётчик стрелков на ленте: белый значок над слотами (место задаёт fit_camera).
	belt_badge = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.border_color = Color("2a2942")
	style.set_border_width_all(5)
	style.set_corner_radius_all(40)
	style.content_margin_left = 22
	style.content_margin_right = 22
	belt_badge.add_theme_stylebox_override("panel", style)
	belt_label = UI.label("", 40)
	belt_label.add_theme_color_override("font_color", Color("2a2942"))
	belt_badge.add_child(belt_label)
	hud.add_child(belt_badge)

	if level_index >= BOOSTERS_FROM or speed_boost_available:
		booster_bar = BoosterBar.make(self)
		hud.add_child(booster_bar)
		booster_bar.position.y -= UI.web_safe_vertical(get_viewport(), "bottom")


	result_panel = ColorRect.new()
	result_panel.color = Color(0, 0, 0, 0.65)
	result_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_panel.hide()
	hud.add_child(result_panel)

	# Карточка с текстом и кнопками по центру экрана (и для итогов, и для паузы).
	var card := UI.card()
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	result_panel.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	card.add_child(box)

	result_title = UI.label("", 56)
	box.add_child(result_title)
	result_text = UI.label("", 30)
	box.add_child(result_text)
	result_buttons = VBoxContainer.new()
	result_buttons.add_theme_constant_override("separation", 14)
	box.add_child(result_buttons)


# Круглая кнопка паузы в левом верхнем углу: две белые полоски.
func make_coins_counter() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -24
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.12, 0.35, 0.55)
	style.set_corner_radius_all(32)
	style.content_margin_left = 10
	style.content_margin_right = 18
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)

	var balance := HBoxContainer.new()
	balance.add_theme_constant_override("separation", 14)
	panel.add_child(balance)
	balance.add_child(UI.coin_text("@ 0", 34, func(value: String) -> Label:
		coins_label = UI.label(value, 34)
		return coins_label))
	var crystal_balance := UI.crystal_amount(Progress.crystals(), 28, 36)
	crystal_balance.accessibility_name = "Кристаллы: %d" % Progress.crystals()
	balance.add_child(crystal_balance)
	update_coins_label()
	return panel


func update_coins_label() -> void:
	coins_label.text = str(Progress.coins())


func make_pause_button() -> Button:
	var button := UI.button("", UI.PURPLE, show_pause, Vector2(88, 88), 36, 44)
	button.position.x = 24
	for x in [30, 50]:
		var bar := ColorRect.new()
		bar.color = Color.WHITE
		bar.size = Vector2(9, 32)
		bar.position = Vector2(x - 4.5, 24)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(bar)
	return button


func toggle_speed() -> void:
	if finished:
		return
	speed_boost_active = not speed_boost_active
	belt_speed = target_belt_speed()
	Progress.set_speed_boost_enabled(speed_boost_active)
	booster_bar.refresh_speed_button()


func add_button(text: String, action: Callable, color: Color) -> void:
	result_buttons.add_child(UI.button(text, color, action))


# Показывает карточку поверх игры с новым набором кнопок.
func show_panel(title: String, text: String) -> void:
	result_title.text = title
	result_text.text = text
	result_text.visible = text != ""
	for b in result_buttons.get_children():
		b.queue_free()
	result_panel.show()
	result_panel.modulate.a = 0.0
	# Твин привязан к панели: она в HUD, который работает и на паузе.
	result_panel.create_tween().tween_property(result_panel, "modulate:a", 1.0, 0.3)


func update_time_label() -> void:
	var seconds := ceili(time_left)
	var value := "%d:%02d" % [seconds / 60, seconds % 60]
	if time_label.text == value:
		return
	time_label.text = value
	time_label.modulate = Color("ff665d") if seconds <= 15 else Color.WHITE


func show_result(won: bool, reason := "Не получилось") -> void:
	if finished:
		return
	finished = true
	if tutorial:
		tutorial.hide()

	if not won:
		fail_sound.play()
		UI.vibrate(250)
		Progress.lose_life(level_index)
		result_panel.get_parent().add_child(ResultScreen.fail("Уровень %d" % (level_index + 1), retry, go_to_menu, reason))
		return
	Progress.complete(level_index)
	win_sound.play()
	UI.vibrate(120)
	var all_done := level_index + 1 >= Level.count()
	var title := "Все уровни" if all_done else "Уровень %d" % (level_index + 1)
	var subtitle := "пройдены!" if all_done else "пройден!"
	result_panel.get_parent().add_child(ResultScreen.win(title, subtitle, Progress.LEVEL_REWARD, claim_reward))


# Монеты зачисляются, а «капают» в счётчик уже на главном экране.
func claim_reward() -> void:
	if reward_claimed:
		return
	reward_claimed = true
	Progress.add_coins(Progress.LEVEL_REWARD)
	go_to_menu()


func show_pause() -> void:
	if finished:
		return
	get_tree().paused = true
	show_panel("Пауза", "")
	add_button("Продолжить", resume, UI.GREEN)
	if Progress.test_config != null:
		add_button("Сменить уровень", show_test_picker, UI.PURPLE)
		add_button("Диагностика фризов", show_performance, UI.PURPLE)
	add_button("Заново", leave.bind("Заново", retry), UI.ORANGE)
	add_button("В меню", leave.bind("Выход", go_to_menu), UI.PURPLE)



func show_performance() -> void:
	show_panel("Кадры · ур. %d" % (level_index + 1), "")
	for phase in PERF_PHASES.size():
		var sample := UI.label("%s\n%s" % [PERF_PHASES[phase], perf_samples.get(phase, "Нужно 2 секунды")], 20)
		result_buttons.add_child(sample)
	add_button("Продолжить", resume, UI.GREEN)
	add_button("Назад", show_pause, UI.PURPLE)


func show_test_picker() -> void:
	var picker := UI.TestLevelPicker.new(level_index + 1)
	show_panel("Тестовый уровень", "Уровни 1–%d" % Level.count())
	result_buttons.add_child(picker)
	add_button("Играть", switch_test_level.bind(picker), UI.GREEN)
	add_button("Назад", show_pause, UI.PURPLE)
	picker.field.text_submitted.connect(func(_value: String): switch_test_level(picker))


func switch_test_level(picker: UI.TestLevelPicker) -> void:
	var number := picker.level_number()
	if number == 0:
		result_text.text = "Введи номер от 1 до %d" % Level.count()
		picker.field.grab_focus()
		return
	Progress.start_test(number)
	level_index = number - 1
	restart()


# Бросить уровень посреди игры стоит жизни — сначала спрашиваем (на обучении жизни не тратятся).
func leave(action: String, then: Callable) -> void:
	if level_index < Progress.FREE_LEVELS:
		then.call()
		return
	hud.add_child(CardScreen.lose_life(action, func():
		Progress.lose_life(level_index)
		then.call(), func(): pass))


# Ещё попытка — если остались жизни, иначе на главный экран ждать новую.
func retry() -> void:
	if Progress.lives() > 0 or level_index < Progress.FREE_LEVELS:
		restart()
	else:
		go_to_menu()


func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func resume() -> void:
	perf_previous_tick = 0
	result_panel.hide()
	get_tree().paused = false


func go_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# Бустер: на ленте становится на одно место больше до конца уровня.
func add_belt_slot() -> void:
	belt_limit += 1
	update_belt_label()
	if not belt_badge_tween or not belt_badge_tween.is_running():
		var base := belt_badge.scale
		belt_badge_tween = belt_badge.create_tween()
		belt_badge_tween.tween_property(belt_badge, "scale", base * 1.3, 0.15)
		belt_badge_tween.tween_property(belt_badge, "scale", base, 0.2)
	if tutorial:
		tutorial.booster_used("slot")


# Бустер «перемешать»: стрелки в колонках меняются местами, высота колонок та же.
# Связанные пары остаются где стояли — иначе пара могла бы встать в одну колонку
# друг за другом и уже никогда не уехать.
func shuffle_columns() -> void:
	var free: Array[Shooter] = []
	for col in columns:
		for s: Shooter in col:
			if s.linked.is_empty():
				free.append(s)
	free.shuffle()
	var k := 0
	for c in columns.size():
		for tier in columns[c].size():
			if columns[c][tier].linked.is_empty():
				var s := free[k]
				k += 1
				columns[c][tier] = s
				s.column = c
				s.hop()
	layout_columns(true)
	if tutorial:
		tutorial.booster_used("shuffle")


# Бустер «любой стрелок»: следующее нажатие выбирает стрелка в любом месте колонки.
func start_picking() -> void:
	picking = true
	booster_bar.set_active("pick", true)
	if tutorial:
		tutorial.booster_used("pick")


func stop_picking() -> void:
	picking = false
	booster_bar.set_active("pick", false)


func pick_any(s: Shooter) -> void:
	if on_belt_count() >= belt_limit:
		flash(belt_badge)
		return
	stop_picking()
	booster_bar.spend("pick")
	unlink(s)
	launch(s)
	if tutorial:
		tutorial.picked()


func flash(label: CanvasItem) -> void:
	var t := create_tween()
	label.modulate = Color.RED
	t.tween_property(label, "modulate", Color.WHITE, 0.4)
