class_name Game
extends Node3D

const Choice = preload("res://scripts/choice_trials.gd")
const Trials = preload("res://scripts/trials.gd")
const SettingsPage := preload("res://scripts/settings_page.gd")
const Icon := SettingsPage.Icon
const Soundtrack := preload("res://scripts/soundtrack.gd")

const FIELD_BACKGROUND := Color("393c60")
const PAUSE_RETRY := Color("ffd52b")
const BALANCE_FONT_SIZE := 26

const MAX_ON_BELT := 5
const FIELD := 18.0          # сторона поля в мире — одна на всех уровнях, мельчают только блоки
const SPEED := 14.0          # единиц мира в секунду
const ENDGAME_SHOOTERS := 5  # считаем всех оставшихся панд, включая запас и бамбук
const ENDGAME_BOOST := 2.0
const ACCELERATION := 6.0    # насколько быстро лента разгоняется (клеток/с за секунду)
const SPACING := 3.45         # расстояние между стрелками на ленте
const MOVE_TIME := 0.3
const COLUMN_STEP := Vector2(4.75, 4.85)
const SLOT_STEP := 4.75
const BIG := 2.16            # пушки в колонках и слотах крупнее, чем на ленте
const BELT_SCALE := 1.58      # размер пушки на ленте
const CAMERA_TILT := 72.0    # угол камеры к полу в градусах: 90 — строго сверху, меньше — видны бока блоков
const TIMER_WARNING := 15
const TIMER_PULSE_PERIOD := 0.8
const TIMER_OUTLINE := Color("2a2942")
const SLOT_COLOR := Color("32344e")
const HUD_TEXT := Color.WHITE

const MOBILE_FRAGMENT_LIMIT := 4
const WEB_3D_WIDTH := 800.0  # сколько точек по ширине рисуется 3D в браузере (см. fit_3d_resolution)

static var level_index := 0
static var prepared_level: Level
static var campaign_maps := preload("res://scripts/campaign_maps.gd").new()


# При просмотре меню не выбираем вариант очереди и не меняем сохранение.
static func prepare_level(index: int) -> void:
	if prepared_level == null or prepared_level.index != index:
		prepared_level = campaign_maps.open_playable(index + 1)
		prepared_level.cache_lane_fronts()


@export var grid: Board
@export var conveyor: Conveyor
@export var camera: Camera3D

var level: Level
var columns: Array[Array] = []
const PandaPipe = preload("res://scripts/panda_pipe.gd")
var pipes: Dictionary[int, PandaPipe] = {}
var pipe_stock := 0
var slots: Array = []
var reserve_glow: Node2D
var reserve_halo := StyleBoxFlat.new()
const ALERT_HALF_PERIOD := 0.45
var reserve_pulse: Tween
var reserve_alert_active := false
var reserve_rim := StandardMaterial3D.new()
const RIM_REST := Color("555b79")
const RIM_ALERT := Color("ff5866")
const SLOT_SIZE := Vector3(4.34, 1.7, 4.2)
var pending: Array[Shooter] = []
var belt: Array[Shooter] = []
# Во время выстрела могут исчезнуть сразу несколько панд. Сохраняем порядок обхода.
var belt_snapshot: Array[Shooter] = []
var last_counts := Vector2i(-1, -1)
var last_seconds := -1
var entering: Dictionary[Shooter, Tween] = {}
var last_entry := -100.0
var belt_clock := 0.0  # игровое время ленты: интервал между въездами считаем по нему, а не по часам
var reserved_entries := 0  # следующие пушки связки уже получили место у въезда
var finished := false
var time_left := 0.0
var time_label: Label
var board_cleared := false
var blocks_remaining := 0
const BlockPipe = preload("res://scripts/block_pipe.gd")
const GeneratorBank = preload("res://scripts/generator_bank.gd")
var block_pipe: Variant
var reward_claimed := false
var belt_speed := SPEED
var speed_access := Progress.SpeedAccess.LOCKED
var speed_trial_end := 0
var speed_boost_active := false
var timed_round := false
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
	var reveals: Array[Vector2i] = []
	var freed: Array[Vector2i] = []
	var melts: Array[Vector2i] = []
	var impact: Level.Hit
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
var piece_mesh: ArrayMesh
var launch_sound: AudioStreamPlayer
var unlock_sound: AudioStreamPlayer
var cover_sound: AudioStreamPlayer
var rustle_sound: AudioStreamPlayer
var crack_sound: AudioStreamPlayer
var break_sound: AudioStreamPlayer
var pop_sound: AudioStreamPlayer
var win_sound: AudioStreamPlayer
var fail_sound: AudioStreamPlayer

var header: VBoxContainer
var hud: CanvasLayer
var tutorial: Tutorial
var booster_bar: BoosterBar
var picking := false  # включён бустер «любой стрелок»: ждём, кого выберут
var belt_limit := MAX_ON_BELT  # бустер добавляет к нему место
var belt_label: Label
var belt_badge: Control
var belt_badge_tween: Tween
var coins_label: Label
var coins_counter: HBoxContainer
var result_panel: UI.PopupLayer
var result_title: Label
var result_text: Label
var result_buttons: VBoxContainer


func _ready() -> void:
	Soundtrack.play(get_tree(), Soundtrack.LEVEL)
	if Trials.active >= 0:
		level = Trials.make_level(Trials.active, Trials.point)
		if Trials.point == Choice.POINT:
			Choice.begin(level.index + 1, Trials.layout)
		time_left = Trials.card_for(Trials.active, Trials.point).seconds
		if Trials.point:
			# Повтор возвращает ту же расстановку во временном профиле испытания.
			Progress.write("campaign_layout_%d" % level.index, Trials.layout)
	else:
		prepare_level(level_index)
		level = prepared_level
		prepared_level = null
		time_left = Level.time_limit_for(level_index)
	# Ограничение действует до выхода из раунда, даже когда таймер обнулился.
	timed_round = time_left > 0.0
	read_speed_access()
	belt_speed = SPEED * ENDGAME_BOOST if speed_boost_active else SPEED
	blocks_remaining = level.blocks_left()
	bullet_mesh.radius = 0.25
	bullet_mesh.height = 0.5
	bullet_mesh.radial_segments = 8 if mobile_web else 12
	bullet_mesh.rings = 4 if mobile_web else 6
	piece_mesh = RoundedBox.make(grid.BLOCK_SIZE, grid.BLOCK_RADIUS, 1)
	# Ограничиваем ширину 3D только на телефонах, на компьютере оставляем полное разрешение.
	if mobile_web:
		fit_3d_resolution()
		get_window().size_changed.connect(fit_3d_resolution)
	configure_antialiasing(get_viewport())
	slots.resize(Level.SLOTS)
	grid.build_level(level, FIELD, conveyor.gap)
	if not level.sources.is_empty():
		block_pipe = GeneratorBank.new()
		block_pipe.load_field(level, grid)
	elif level.pipe_extra:
		block_pipe = BlockPipe.new(level, grid)
	conveyor.build(FIELD, level.size)
	make_slot_visuals()
	var background_layer := make_wallpaper()
	make_hud(background_layer)
	make_sounds()

	var data := level.attempt_columns()
	for c in data.size():
		columns.append([])
	var groups := {}
	for c in columns.size():
		for item in data[c]:
			if item.get("pipe", false):
				if not pipes.has(c):
					pipes[c] = PandaPipe.new()
					add_child(pipes[c])
				pipes[c].stock.append(item)
				pipe_stock += 1
				continue
			var s := spawn_panda(c, item)
			if item.has("pair"):
				if not groups.has(item.pair):
					groups[item.pair] = []
				groups[item.pair].append(s)
	release_pipes(false)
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

	if OS.has_feature("web") and Trials.active < 0 and not Tutorial.replaying:
		hud.add_child(ResultScreen.TextWarmup.new(level_index + 1, timed_round), false, Node.INTERNAL_MODE_BACK)
	begin_lessons()


func spawn_panda(c: int, item: Dictionary) -> Shooter:
	var s := Shooter.new()
	add_child(s)
	s.scale = Vector3.ONE * BIG
	s.setup(item.color, item.ammo)
	s.rotation.y = PI  # мордой к игроку
	s.face_player(true, false)
	s.hideable = item.get("hide", false)
	if item.has("lock"):
		s.lock_with(item.lock)
	s.column = c
	columns[c].append(s)
	return s


func release_pipes(animated: bool) -> void:
	var released := false
	for c in pipes.keys():
		var pipe := pipes[c]
		if not columns[c].is_empty():
			if not animated:
				pipe.refresh()
			continue
		released = true
		var panda := spawn_panda(c, pipe.stock.pop_front())
		pipe_stock -= 1
		panda.position = pipe.position if animated else column_position(c, 0)
		if pipe.stock.is_empty():
			pipes.erase(c)
		pipe.refresh(animated)
	# Если несколько колонок освободились одновременно, хватает одного шелеста.
	if animated and released:
		if not rustle_sound:
			rustle_sound = make_player(preload("res://sounds/bamboo_rustle.wav"), 1)
			rustle_sound.volume_db = -8.0
		rustle_sound.play()


func begin_lessons() -> void:
	var enabled := Progress.read("guide_skip") == 0
	if enabled and Tutorial.has_lesson(level_index, level.lesson_id()):
		tutorial = Tutorial.make(self)
	offer_gift()


func offer_gift() -> void:
	var gift := booster_bar.next_gift()
	if gift.is_empty():
		if tutorial:
			tutorial.start()
		return
	get_tree().paused = true
	hud.add_child(CardScreen.booster_gift(gift, func():
		Progress.take_booster_gift(gift)
		booster_bar.refresh()
		get_tree().paused = false
		if Progress.read("guide_skip") == 0:
			if not tutorial:
				tutorial = Tutorial.make(self)
			tutorial.booster_hint(gift)))


func _process(delta: float) -> void:
	if block_pipe:
		block_pipe.advance(delta)
	update_shot_effects(delta)
	if block_pipe:
		block_pipe.commit()
	if finished:
		update_links()
		return
	# Возврат из фона тоже учитывает реальное время. Не читаем сохранение каждый кадр.
	if speed_trial_end > 0 and Progress.now() >= speed_trial_end:
		sync_speed_access()
	if time_label and not board_cleared:
		time_left = maxf(0.0, time_left - delta)
		update_time_label()
		if time_left == 0.0:
			show_result(false, ResultScreen.TIMEOUT)
			return
	delta = steady_delta(delta)
	belt_clock += delta
	var target := target_belt_speed()
	var previous_speed := belt_speed
	belt_speed = move_toward(belt_speed, target, ACCELERATION * delta)
	# В раунде с таймером кнопка показывает фактическую скорость после разгона.
	if timed_round and previous_speed != belt_speed and belt_speed == target:
		if booster_bar and booster_bar.speed_button:
			booster_bar.refresh_speed_button()
	conveyor.scroll(belt_speed * delta)
	try_enter()
	belt_snapshot.assign(belt)
	for s in belt_snapshot:
		move_on_belt(s, delta)
		if finished:
			break
	update_links()
	update_belt_label()


# Один и тот же фильтр на коротких и длинных кадрах: резкое переключение на
# исходный delta учитывало скачок дважды. После сворачивания не догоняем паузу.
func steady_delta(delta: float) -> float:
	frame_time = lerpf(frame_time, minf(delta, 0.1), 0.25)
	return frame_time


# Пробный кадр и игра должны использовать одно и то же сглаживание.
func configure_antialiasing(viewport: Viewport) -> void:
	if not mobile_web and not OS.has_feature("mobile"):
		viewport.msaa_3d = Viewport.MSAA_4X


# Ограничиваем число пикселей на экранах с высокой плотностью.
func fit_3d_resolution() -> void:
	get_viewport().scaling_3d_scale = clampf(WEB_3D_WIDTH / get_window().size.x, 0.5, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T and not event.is_command_or_control_pressed():
		grid.toggle_shading()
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

# Центр наклонённой модели выше лап. Проецируем его на плоскость нажатия
# с учётом прыжка. Половина зоны чуть меньше половины шага между соседями.
const BODY_CENTER := Vector3(0, 0.77, 0)
const TAP_HALF := Vector2(2.05, 2.40)


func panda_area(s: Shooter) -> Rect2:
	var center := s.visual.to_global(BODY_CENTER)
	var floor_point := center - camera.basis.z * (center.y / camera.basis.z.y)
	var area := Rect2(Vector2(floor_point.x, floor_point.z) - TAP_HALF, TAP_HALF * 2)
	if s.state == Shooter.State.IN_SLOT:
		# В запасе сохраняем и прежнюю область внизу ячейки.
		area.end.y = maxf(area.end.y, s.position.z + 1.8)
	return area


func panda_screen_area(s: Shooter) -> Rect2:
	var area := panda_area(s)
	var start := camera.unproject_position(Vector3(area.position.x, 0, area.position.y))
	return Rect2(start, camera.unproject_position(Vector3(area.end.x, 0, area.end.y)) - start)


func pick(point: Vector3) -> Shooter:
	var candidates: Array[Shooter] = []
	for col in columns:
		if not col.is_empty():
			candidates.append(col[0])
	for s in slots:
		if s and s.state == Shooter.State.IN_SLOT:
			candidates.append(s)
	return nearest_panda(point, candidates)


# Бустер открывает все видимые ряды, но не запас и не содержимое бамбука.
func pick_in_columns(point: Vector3) -> Shooter:
	var candidates: Array[Shooter] = []
	for col in columns:
		candidates.append_array(col)
	return nearest_panda(point, candidates)


func nearest_panda(point: Vector3, candidates: Array[Shooter]) -> Shooter:
	var tap := Vector2(point.x, point.z)
	var nearest: Shooter
	var best := INF
	for s in candidates:
		if not s.visible:
			continue
		var area := panda_area(s)
		if not area.has_point(tap):
			continue
		# Во время сдвига или перемешивания зоны могут пересечься.
		var distance := area.get_center().distance_squared_to(tap)
		if distance < best:
			best = distance
			nearest = s
	return nearest


func launch_order(s: Shooter) -> Array[Shooter]:
	var group: Array[Shooter] = [s]
	group.append_array(s.linked)
	if group.size() >= 3:
		group.remove_at(0)
		group.insert(s.link_order, s)
		if Shooter.reverse_link(group.size(), s.link_order):
			group.reverse()
	return group


func send_to_belt(s: Shooter) -> void:
	var group := launch_order(s)
	if not group.all(func(member): return can_go(member, group)):
		for member in group:
			member.wiggle()
		return
	if on_belt_count() + group.size() > belt_limit:
		flash(belt_badge)
		return
	launch_group(group)
	if tutorial:
		tutorial.shooter_sent(s)
		if on_belt_count() >= belt_limit:
			tutorial.belt_full()


func can_go(s: Shooter, group: Array[Shooter]) -> bool:
	if not s.lock_id.is_empty():
		return false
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


func launch_group(group: Array[Shooter]) -> void:
	var from_columns := group[0].state == Shooter.State.IN_COLUMN
	if Trials.active >= 0 and Trials.point == Choice.POINT:
		Choice.record(self, from_columns)
	for s in group:
		s.lap_ammo = s.ammo
		if s.state == Shooter.State.IN_COLUMN:
			s.show()
			# Бустером можно взять и скрытого из глубины колонки — он сразу открывается.
			s.set_hidden(false, false)
			s.set_dimmed(false)
			columns[s.column].erase(s)
			s.column = -1
		else:
			release_slot(s)
		s.state = Shooter.State.WAITING
		s.hop()
		pending.append(s)
	if from_columns:
		if pipe_stock > 0:
			release_pipes(true)
		layout_columns(true)
	else:
		compact_slots()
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
		var room := (SPACING + SPEED * ENDGAME_BOOST * MOVE_TIME) * group_size
		for b in belt:
			if b.distance > conveyor.length - room and starts_another_lap(b):
				return
		reserved_entries = group_size
	reserved_entries -= 1

	pending.pop_front()
	last_entry = now
	s.state = Shooter.State.MOVING
	layout_pending()

	var t := move(s, conveyor.rider_position(0.0))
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


func columns_empty() -> bool:
	return columns.all(func(col): return col.is_empty())


# Ускоряем ленту, когда на всём уровне осталось не больше пяти пушек.
func target_belt_speed() -> float:
	var manual := speed_boost_active and not timed_round
	return SPEED * ENDGAME_BOOST if manual or endgame() else SPEED


func endgame() -> bool:
	var remaining := pipe_stock + on_belt_count() + slots.size() - slots.count(null)
	for col in columns:
		remaining += col.size()
	return remaining <= ENDGAME_SHOOTERS


# Обновляется и в _process, и отдельно: на паузе (подарок, обучение) _process стоит.
func update_belt_label() -> void:
	var counts := Vector2i(on_belt_count(), belt_limit)
	if counts != last_counts:
		last_counts = counts
		belt_label.text = "%d/%d" % [counts.x, counts.y]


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
		var step := minf(left, minf(0.5, FIELD / level.size))
		left -= step
		s.distance += step
		if s.distance >= conveyor.exit_distance and not starts_another_lap(s):
			s.position = conveyor.point(conveyor.exit_distance)
			finish_lap(s)
			return
		if s.distance >= conveyor.length:
			s.distance -= conveyor.length
		var lane: Vector2i = conveyor.lane_at(s.distance)
		if lane != s.last_lane:
			s.last_lane = lane
			if lane.x >= 0 and shoot(s, lane):
				return
	var pose := conveyor.rider_pose(s.distance)
	s.position = pose.origin
	s.rotation.y = rotation_towards(-pose.basis.z)


# Возвращает true, если стрелок исчез с ленты.
func shoot(s: Shooter, lane: Vector2i) -> bool:
	if s.ammo <= 0:
		return false  # пустой из пары просто едет за напарником
	var cell := level.first_block(lane.x, lane.y)
	var before := level.destroyed
	var impact := level.hit(cell, s.color)
	if impact == Level.Hit.MISS:
		return false

	blocks_remaining -= level.destroyed - before
	s.ammo -= 1
	s.update_label()
	fire_projectile(s, cell, impact)

	if blocks_remaining == 0:
		board_cleared = true
		# Дожидаемся последнего попадания и рассыпания блока. На паузе время стоит.
		get_tree().create_timer(BULLET_TIME + FRAGMENT_TIME, false).timeout.connect(show_result.bind(true))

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
	# Последний выстрел связки может застать напарницу на пути в запас.
	if s.landing and s.landing.is_valid():
		s.landing.kill()
	if s.slot >= 0:
		release_slot(s)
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
		# На ×2 несколько панд могут ещё лететь в уже занятые ими ячейки.
		# Перед окном проигрыша показываем все пять на своих местах.
		for panda: Shooter in slots:
			if panda.slot_slide and panda.slot_slide.is_valid():
				panda.slot_slide.custom_step(MOVE_TIME + 0.01)
			if panda.landing and panda.landing.is_valid():
				panda.landing.custom_step(MOVE_TIME + 0.01)
		show_result(false, ResultScreen.OVERFLOW)
		return
	slots[i] = s
	update_reserve_alert()
	s.slot = i
	s.slot_target = slot_position(i)
	s.state = Shooter.State.MOVING
	# Сначала спускаемся вдоль левого края, затем поворачиваем к свободному слоту.
	var start := s.position
	var bend := Vector3(start.x, 0, bottom_edge() + 3.0)
	var t := s.create_tween()
	s.landing = t
	t.tween_method(func(progress: float):
		if s.slot >= 0:
			s.position = start.bezier_interpolate(bend, bend, s.slot_target, progress),
		0.0, 1.0, MOVE_TIME)
	t.parallel().tween_property(s, "rotation:y", nearest_turn(s.rotation.y, PI), MOVE_TIME)
	s.face_player(true)
	t.parallel().tween_property(s, "scale", Vector3.ONE * BIG, MOVE_TIME)
	t.tween_callback(func():
		if s.slot < 0:
			return
		s.position = s.slot_target
		s.state = Shooter.State.IN_SLOT
		if tutorial:
			tutorial.landed_in_slot(s))


func fire_projectile(s: Shooter, cell: Vector2i, impact: Level.Hit) -> void:
	var bullet := take_effect(bullet_pool, bullet_mesh)
	bullet.cell = cell
	bullet.impact = impact
	bullet.reveals.assign(level.revealed)
	bullet.melts.assign(level.melted)
	bullet.freed.assign(level.freed)
	bullet.color = Level.COLORS[s.color]
	bullet.origin = s.muzzle_position()
	bullet.target = grid.cell_to_world(cell)
	bullet.material_override = color_material(bullet.color.lightened(0.3))
	bullet.position = bullet.origin
	bullet.scale = Vector3.ONE
	flying_bullets.append(bullet)


func collect_key(cell: Vector2i) -> void:
	var icon: Sprite3D = grid.key_icons[cell]
	grid.key_icons.erase(cell)
	var id: String = icon.get_meta("key_id")
	var start := icon.global_position
	var target := start
	unlock_sound.play()
	for col in columns:
		for panda: Shooter in col:
			if panda.lock_id == id:
				target = panda.lock_icon.global_position
				panda.unlock()
	# Замок больше не мешает ходу. Движение ключа не задерживает ввод.
	var bend := start.lerp(target, 0.5) + Vector3.UP * 3.0
	var flight := icon.create_tween()
	flight.tween_method(func(t: float):
		icon.global_position = start.bezier_interpolate(bend, bend, target, t), 0.0, 1.0, 0.28)
	flight.tween_property(icon, "scale", Vector3.ZERO, 0.09)
	flight.tween_callback(icon.queue_free)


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
	var cover_hit := false
	for i in range(flying_bullets.size() - 1, -1, -1):
		var bullet := flying_bullets[i]
		bullet.age += delta
		if bullet.age >= BULLET_TIME:
			for thawed in bullet.melts:
				grid.melt_ice(thawed)
			for opened in bullet.reveals:
				grid.reveal_block(opened)
			var egg := grid.pockets.has(bullet.cell)
			if egg:
				if bullet.impact == Level.Hit.COVER:
					grid.remove_cover(bullet.cell)
					crack_sound.play()
				else:
					grid.remove_block(bullet.cell)
					break_sound.play()
			elif bullet.impact == Level.Hit.SNAKE:
				grid.retreat_snake(bullet.cell)
				pop_effect(bullet.target, bullet.color)
			elif bullet.impact == Level.Hit.BARRIER:
				var side := bullet.cell.x - level.size
				var moved := grid.barriers.hit(Level.BARRIER_SIDES[side], bullet.color)
				assert(moved)
				pop_effect(bullet.target, bullet.color)
				cover_hit = true
			elif bullet.impact == Level.Hit.GATE:
				grid.tick_device(bullet.cell)
				cover_hit = true
			elif bullet.impact == Level.Hit.REFILL:
				grid.tick_device(bullet.cell)
				pop_effect(bullet.target, bullet.color)
			elif bullet.impact == Level.Hit.COVER:
				grid.remove_cover(bullet.cell)
				cover_hit = true
			else:
				for origin in bullet.freed:
					collect_key(origin)
				grid.remove_block(bullet.cell)
				if block_pipe:
					block_pipe.impact(bullet.cell)
				pop_effect(bullet.target, bullet.color)
			release_effect(flying_bullets, bullet_pool, i)
			hit = hit or not egg
		else:
			bullet.position = bullet.origin.lerp(bullet.target, bullet.age / BULLET_TIME)
	if hit and hit_sound_cooldown == 0.0:
		if cover_hit:
			cover_sound.play()
		else:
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
		link_cylinder.material = tube_material()
		link_sphere.material = link_cylinder.material
	# Отдельные партии для каждой дуги, чтобы неподвижные связки не обновлялись.
	var parts := link_batch(link_cylinder, LINK_SEGMENTS, a, b)
	var joints := link_batch(link_sphere, LINK_SEGMENTS - 1, a, b)
	links.append({"a": a, "b": b, "parts": parts, "joints": joints,
		"start": Vector3.INF, "end": Vector3.INF, "radius": -1.0})


class LinkBatch extends MultiMeshInstance3D:
	var poses: Array[Transform3D] = []

	func place(index: int, pose: Transform3D) -> void:
		poses[index] = pose
		multimesh.set_instance_transform(index, pose)


func link_batch(mesh: Mesh, count: int, a: Shooter, b: Shooter) -> LinkBatch:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	for i in count:
		var owner := a if i < LINK_SEGMENTS / 2 else b
		batch.set_instance_color(i, Level.COLORS[owner.color].lightened(0.24))
	var node := LinkBatch.new()
	node.poses.resize(count)
	node.multimesh = batch
	add_child(node)
	return node


func tube_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.25
	mat.metallic_specular = 0.4
	return mat


func shrink_link(part: LinkBatch) -> void:
	var batch := part.multimesh
	var poses := part.poses
	var tween := part.create_tween()
	tween.tween_method(func(factor: float):
		for i in poses.size():
			batch.set_instance_transform(i, poses[i].scaled_local(Vector3.ONE * factor))
	, 1.0, 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(part.queue_free)


func unlink(s: Shooter) -> void:
	var group := s.linked.duplicate()
	group.append(s)
	for member in group:
		member.linked.clear()
	for l in links.duplicate():
		if group.has(l.a):
			links.erase(l)
			for part: LinkBatch in [l.parts, l.joints]:
				shrink_link(part)


# Дуга — кривая Безье от макушки одного стрелка через точку повыше к макушке другого.
# Стрелки двигаются (и меняют размер: на ленте они мельче) — дуга следует за ними.
func update_links() -> void:
	for l in links:
		var a: Shooter = l.a
		var b: Shooter = l.b
		var size := (a.scale.x + b.scale.x) / 2.0
		var from := a.position + Vector3(0, 1.05 * a.scale.x, 0)
		var to := b.position + Vector3(0, 1.05 * b.scale.x, 0)
		var radius := 0.18 * size
		if l.start == from and l.end == to and l.radius == radius:
			continue
		l.start = from
		l.end = to
		l.radius = radius
		var top := (from + to) / 2.0 + Vector3.UP * (0.45 * size)
		if a.state == Shooter.State.ON_BELT and b.state == Shooter.State.ON_BELT:
			# Середина дуги следует за поворотом, включая переход через ноль.
			var half := conveyor.length * 0.5
			var offset := wrapf(b.distance - a.distance, -half, half)
			var mid := conveyor.rider_position(a.distance + offset * 0.5)
			top += 2.0 * mid - a.position - b.position
		var prev := from
		for i in LINK_SEGMENTS:
			var t := (i + 1.0) / LINK_SEGMENTS
			var pos := from.lerp(top, t).lerp(top.lerp(to, t), t)
			place_tube(l.parts, i, prev, pos, radius)
			if i < LINK_SEGMENTS - 1:
				l.joints.place(i, Transform3D(Basis.from_scale(Vector3.ONE * radius), pos))
			prev = pos


func place_tube(batch: LinkBatch, index: int, p: Vector3, q: Vector3, radius: float) -> void:
	var dir := q - p
	var length := dir.length()
	if length < 0.001:
		return
	var y := dir / length
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	batch.place(index, Transform3D(Basis(x * radius, y * length, x.cross(y) * radius), (p + q) / 2.0))


# ---------- Раскладка ----------

func bottom_edge() -> float:
	return conveyor.center + conveyor.EXTRA_DEPTH + conveyor.road_width / 2.0


func slot_position(i: int) -> Vector3:
	return Vector3((i - (slots.size() - 1) / 2.0) * SLOT_STEP, 0, bottom_edge() + 4.85)


func release_slot(s: Shooter) -> void:
	if s.slot_slide:
		s.slot_slide.kill()
		s.slot_slide = null
	slots[s.slot] = null
	s.slot = -1


# Сдвигает стрелков в слотах влево, чтобы свободные места всегда были справа.
func compact_slots() -> void:
	update_reserve_alert()
	var taken := slots.filter(func(s): return s != null)
	for i in slots.size():
		var s: Shooter = taken[i] if i < taken.size() else null
		slots[i] = s
		if s and s.slot != i:
			s.slot = i
			# Цель сдвигается и во время посадки, включая кадр перед IN_SLOT.
			if s.slot_slide:
				s.slot_slide.kill()
			s.slot_slide = s.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			s.slot_slide.tween_property(s, "slot_target", slot_position(i), MOVE_TIME)


func column_position(c: int, tier: int) -> Vector3:
	return Vector3((c - (columns.size() - 1) / 2.0) * COLUMN_STEP.x, 0, bottom_edge() + 11.35 + tier * COLUMN_STEP.y)


func layout_columns(animated: bool) -> void:
	var visible_bottom := get_viewport().get_visible_rect().end.y
	for c in pipes:
		var pipe := pipes[c]
		var outlet := column_position(c, columns[c].size())
		# В глубокой очереди не показываем счётчик сквозь ряд бустеров.
		var limit := booster_bar.global_position.y if booster_bar else visible_bottom
		pipe.visible = camera.unproject_position(outlet).y < limit
		if animated and not pipe.position.is_equal_approx(outlet):
			create_tween().tween_property(pipe, "position", outlet, MOVE_TIME)
		else:
			pipe.position = outlet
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
			# Связанных не прячем: игрок должен видеть, кого тянет за собой пара.
			s.set_hidden(s.hideable and tier > 0 and s.linked.is_empty(), animated)
			s.set_dimmed(tier > 0)
			if animated and not s.position.is_equal_approx(target):
				move(s, target)
			else:
				s.position = target


# Очередь собирается справа от въезда, оставляя левый край свободным для схода в слоты.
func layout_pending() -> void:
	var entry := conveyor.point(0.0)
	for i in pending.size():
		move(pending[i], Vector3(entry.x + 1.5 + i * SPACING, 0, bottom_edge() + 1.65))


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

# Не доигрываем короткие эффекты прошлого кадра при возврате из фона.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and OS.has_feature("web"):
		for sound in [launch_sound, pop_sound, cover_sound, unlock_sound, rustle_sound, crack_sound, break_sound]:
			if is_instance_valid(sound):
				sound.stop()


# Основные эффекты синтезирует tools/make_sounds.py. Шелест загружается при выходе панды.
func make_sounds() -> void:
	if not level.egg_counts.is_empty():
		crack_sound = make_player(load("res://sounds/egg_crack.wav"), 2)
		crack_sound.volume_db = -4.0
		break_sound = make_player(load("res://sounds/egg_break.wav"), 2)
		break_sound.volume_db = -5.0
	launch_sound = make_player(preload("res://sounds/launch.wav"), 2)
	launch_sound.volume_db = -14.0
	# Несколько вариантов сухого «тика» и небольшой разброс высоты, чтобы очередь не звучала механически.
	var pops := AudioStreamRandomizer.new()
	for sound in [preload("res://sounds/pop_1.wav"), preload("res://sounds/pop_2.wav"),
			preload("res://sounds/pop_3.wav"), preload("res://sounds/pop_4.wav")]:
		pops.add_stream(-1, sound)
	pops.random_pitch = 1.06
	unlock_sound = make_player(preload("res://sounds/coin.wav"), 2)
	unlock_sound.volume_db = -12.0
	unlock_sound.pitch_scale = 1.18
	cover_sound = make_player(preload("res://sounds/pop_2.wav"), 2)
	cover_sound.pitch_scale = 0.72
	cover_sound.volume_db = -13.0
	pop_sound = make_player(pops, 8)
	pop_sound.volume_db = -12.0
	win_sound = make_player(preload("res://sounds/win.wav"), 1)
	win_sound.volume_db = -10.0
	fail_sound = make_player(preload("res://sounds/fail.wav"), 1)
	fail_sound.volume_db = -10.0


func make_player(stream: AudioStream, polyphony: int) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = Soundtrack.EFFECTS
	player.stream = stream
	player.max_polyphony = polyphony
	add_child(player)
	return player


# ---------- Оформление ----------

# У каждой ячейки свой ореол, а яркость меняем у всей группы.
func make_reserve_glow(layer: CanvasLayer) -> void:
	reserve_glow = Node2D.new()
	reserve_halo.bg_color = Color("ed435780")
	reserve_halo.shadow_color = Color("ff304cda")
	for i in slots.size():
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", reserve_halo)
		reserve_glow.add_child(panel)
	layer.add_child(reserve_glow)
	reserve_glow.hide()
	set_alert_strength(0.0)


func set_alert_strength(strength: float) -> void:
	reserve_glow.modulate.a = strength
	reserve_rim.albedo_color = RIM_REST.lerp(RIM_ALERT, strength)


func free_reserve_slots() -> int:
	return slots.count(null)


func update_reserve_alert() -> void:
	# Пока свободно не больше одного места, сохраняем фазу пульса.
	var free := free_reserve_slots()
	var danger := free <= 1
	if danger == reserve_alert_active:
		return
	reserve_alert_active = danger
	if reserve_pulse:
		reserve_pulse.kill()
	reserve_pulse = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if danger:
		reserve_glow.show()
		set_alert_strength(0.56)
		reserve_pulse.set_loops()
		reserve_pulse.tween_method(set_alert_strength, 0.56, 1.0, ALERT_HALF_PERIOD)
		reserve_pulse.tween_method(set_alert_strength, 1.0, 0.56, ALERT_HALF_PERIOD)
	else:
		reserve_pulse.tween_method(set_alert_strength, reserve_glow.modulate.a, 0.0, 0.24)
		reserve_pulse.tween_callback(reserve_glow.hide)


# Статические ободки и углубления рисуем двумя группами. Пульс остаётся у общего материала.
static func slot_meshes() -> Array[ArrayMesh]:
	return [RoundedBox.make(SLOT_SIZE, 0.89, 5), RoundedBox.make(Vector3(4.02, 1.5, 3.88), 0.73, 5)]


func make_slot_visuals() -> void:
	var meshes := slot_meshes()
	for layer in 2:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = meshes[layer]
		batch.instance_count = slots.size()
		for i in slots.size():
			batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, slot_position(i)))
		var node := MultiMeshInstance3D.new()
		node.multimesh = batch
		node.material_override = reserve_rim if layer == 0 else color_material(SLOT_COLOR)
		node.scale.y = 0.09 if layer == 0 else 0.08
		node.position.y = 0.0 if layer == 0 else 0.08
		add_child(node)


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
	# Над панелью бустеров оставляем место для первого доступного ряда пушек.
	var top := -bottom_edge() - Conveyor.RAIL_WIDTH * 0.5
	var bottom := column_position(0, 1 if pipe_stock > 0 else 0).z + BIG
	var need_width := (conveyor.center * 2.0 + conveyor.road_width + Conveyor.RAIL_WIDTH) / 0.98
	var need_height := bottom - top
	# Заголовок с таймером выше обычного. Учитываем реальную высоту текста.
	var header_space := maxf(header.position.y + header.get_combined_minimum_size().y, UI.header_row_center(get_viewport()) + 48.0) + 12.0
	var play_height := view.y - header_space
	if booster_bar:
		play_height += booster_bar.offset_top - 16.0
	# На широком экране (браузер, компьютер) упираемся в высоту, на телефоне — в ширину.
	# Камера наклонена, поэтому глубина на экране сжимается в sin(угла) раз.
	var tilt := deg_to_rad(CAMERA_TILT)
	camera.rotation = Vector3(-tilt, 0, 0)
	camera.size = maxf(need_width, need_height * sin(tilt) * view.x / maxf(play_height, 1.0))
	var visible_depth := camera.size * view.y / view.x / sin(tilt)
	var center := Vector3(0, 0, top + visible_depth * (0.5 - header_space / view.y))
	camera.position = center + camera.basis.z * 60.0
	layout_reserve_glow()
	place_belt_badge()
	layout_columns(false)


func layout_reserve_glow() -> void:
	var half := Vector3(SLOT_SIZE.x, 0, SLOT_SIZE.z) * 0.5
	var pixels := get_viewport().get_visible_rect().size.x / camera.size
	# Даже на узких экранах оставляем просвет между соседними тенями.
	reserve_halo.shadow_size = floori((SLOT_STEP - SLOT_SIZE.x) * pixels * 0.44)
	reserve_halo.set_corner_radius_all(roundi(0.89 * pixels))
	for i in slots.size():
		var panel := reserve_glow.get_child(i) as Panel
		var at := slot_position(i)
		panel.position = camera.unproject_position(at - half)
		panel.size = camera.unproject_position(at + half) - panel.position


# Значок счётчика — в разрыве ленты, в масштабе поля.
func place_belt_badge() -> void:
	if belt_badge_tween:
		belt_badge_tween.kill()
	# Плашка продолжает обе внешние и обе внутренние границы ленты.
	var corner := Vector3(-conveyor.center, 0, conveyor.point(0).z)
	var half := (conveyor.road_width + Conveyor.RAIL_WIDTH) * 0.5
	var upper := camera.unproject_position(corner + Vector3(-half, Conveyor.RAIL_HEIGHT, -half))
	var lower := camera.unproject_position(corner + Vector3(half, 0, half))
	var bounds := lower - upper
	belt_badge.scale = Vector2.ONE * bounds.x / 112.0
	belt_badge.size = bounds / belt_badge.scale
	belt_badge.pivot_offset = belt_badge.size * 0.5
	belt_badge.position = (upper + lower) * 0.5 - belt_badge.pivot_offset


func screen_to_world(screen: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	return origin + dir * (-origin.y / dir.y)


# ---------- Интерфейс ----------

func make_wallpaper() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var backdrop := ColorRect.new()
	backdrop.color = FIELD_BACKGROUND
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(backdrop)
	if OS.has_feature("web"):
		var edges := JavaScriptBridge.get_interface("gameBackdrop")
		if edges != null:
			var color := "#" + FIELD_BACKGROUND.to_html(false)
			edges.setEdgeColors(color, color)
	return layer


func make_hud(background_layer: CanvasLayer) -> void:
	hud = CanvasLayer.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS  # кнопки паузы работают, пока игра стоит
	add_child(hud)

	header = VBoxContainer.new()
	header.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	header.grow_horizontal = Control.GROW_DIRECTION_BOTH
	header.position.y = UI.header_row_center(get_viewport()) - 43.0
	header.add_theme_constant_override("separation", 0)
	hud.add_child(header)
	var trial := Trials.active
	var title := UI.label("Испытание" if trial >= 0 else "Уровень %d" % (level_index + 1), 40)
	var tint := Trials.color(trial, Trials.point) if trial >= 0 else UI.level_color(level_index)
	title.add_theme_color_override("font_color", tint.lightened(0.42))
	title.add_theme_color_override("font_outline_color", Color("171b3b"))
	title.add_theme_constant_override("outline_size", 7)
	header.add_child(title)
	var badge_tier := Level.display_difficulty(level_index)
	var subtitle: String = Level.DIFFICULTY_NAMES[badge_tier] if badge_tier != 0 else ""
	if trial >= 0:
		if Trials.point == Trials.PREVIEW:
			title.text = "Проба %d · %d" % [level.index + 1, Trials.layout + 1]
		elif Trials.point == Trials.CHAPTER:
			title.text = "Тест %02d · %d" % [trial + 1, Trials.layout + 1]
		elif Trials.point:
			title.text = "№%d · %d" % [level.index + 1 if Trials.point == Choice.POINT else Trials.point, Trials.layout + 1]
		subtitle = Trials.card_for(trial, Trials.point).label if Trials.point in [Trials.CHAPTER, Trials.PREVIEW] else Trials.CARDS[trial].label
	if not subtitle.is_empty():
		var info := UI.label(subtitle, 24)
		info.add_theme_color_override("font_color", HUD_TEXT)
		info.modulate = Color(1, 1, 1, 0.7)
		header.add_child(info)
	elif time_left <= 0.0:
		header.position.y = UI.header_row_center(get_viewport()) - title.get_combined_minimum_size().y * 0.5
	if time_left > 0.0:
		time_label = UI.label("", 30)
		# Резервируем ширину для всех цифр, чтобы секундомер не смещался.
		time_label.custom_minimum_size.x = 76
		time_label.resized.connect(func(): time_label.pivot_offset = time_label.size * 0.5)
		time_label.add_theme_color_override("font_outline_color", TIMER_OUTLINE)
		time_label.add_theme_constant_override("outline_size", 8)
		var timer_row := HBoxContainer.new()
		timer_row.add_theme_constant_override("separation", 13)
		timer_row.custom_minimum_size.y = 48
		time_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		timer_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var timer_icon := Control.new()
		timer_icon.custom_minimum_size = Vector2(32, 32)
		timer_icon.draw.connect(func():
			UI.draw_stopwatch(timer_icon, timer_icon.size * 0.5, timer_icon.size.x))
		timer_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer_row.add_child(timer_icon)
		timer_row.add_child(time_label)
		header.add_child(timer_row)
		update_time_label()

	var center_y := UI.header_row_center(get_viewport())
	var pause_button := make_pause_button()
	pause_button.position.y = center_y - 40.0
	hud.add_child(pause_button)
	coins_counter = make_coins_counter()
	hud.add_child(coins_counter)
	UI.center_header_counter(coins_counter, center_y)

	# Счётчик стрелков на ленте: значок между торцами (место задаёт fit_camera).
	belt_badge = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = conveyor.road_color
	style.border_color = conveyor.rail_color
	style.set_border_width_all(5)
	style.set_corner_radius_all(28)
	style.border_width_bottom = 8
	style.shadow_color = Color(0.06, 0.06, 0.18, 0.5)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 2)
	belt_badge.add_theme_stylebox_override("panel", style)
	belt_label = UI.label("", 43)
	belt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	belt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	belt_label.add_theme_color_override("font_color", HUD_TEXT)
	belt_badge.add_child(belt_label)
	# На повторном круге панда проходит поверх счётчика.
	background_layer.add_child(belt_badge)
	make_reserve_glow(background_layer)

	booster_bar = BoosterBar.make(self)
	hud.add_child(booster_bar)
	booster_bar.position.y -= UI.web_safe_vertical(get_viewport(), "bottom")


	result_panel = UI.PopupLayer.new()
	hud.add_child(result_panel)
	var card := result_panel.card

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	card.add_child(box)

	result_title = UI.label("", 50)
	UI.Finish.heading(result_title)
	box.add_child(result_title)
	result_text = UI.label("", 30)
	UI.Finish.typeface(result_text, UI.INSET, 4)
	box.add_child(result_text)
	result_buttons = VBoxContainer.new()
	result_buttons.add_theme_constant_override("separation", 14)
	box.add_child(result_buttons)


func make_coins_counter() -> HBoxContainer:
	coins_label = UI.label(str(Progress.coins()), BALANCE_FONT_SIZE)
	var balance := UI.header_balances(CoinIcon.make(34), coins_label)
	balance.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	balance.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	balance.position.x -= 24
	# Оставляем место под заголовок даже при длинных балансах.
	var fit_balance := func():
		balance.pivot_offset = Vector2(balance.size.x, balance.size.y * 0.5)
		balance.scale = Vector2.ONE * minf(1.0, 204.0 / maxf(balance.size.x, 1.0))
	balance.resized.connect(fit_balance)
	fit_balance.call()
	return balance


func update_coins_label() -> void:
	coins_label.text = str(Progress.coins())


func make_pause_button() -> Button:
	var button := UI.round_button("Пауза", Color("9861e8"), 88, show_pause)
	button.name = "PauseButton"
	button.position.x = 24
	var bar := StyleBoxFlat.new()
	bar.set_corner_radius_all(4)
	bar.bg_color = Color.WHITE
	bar.shadow_color = ResultScreen.OUTLINE
	bar.shadow_size = 3
	bar.shadow_offset = Vector2(0, 2)
	button.draw.connect(func():
		for x in [34, 54]:
			button.draw_style_box(bar, Rect2(x - 6, 25, 12, 34)))
	return button


func read_speed_access() -> void:
	speed_access = Progress.speed_access()
	speed_trial_end = Progress.read("speed_trial_until") if speed_access == Progress.SpeedAccess.TRIAL else 0
	speed_boost_active = not timed_round and Progress.speed_boost_enabled()


func sync_speed_access() -> void:
	var previous := speed_boost_active
	read_speed_access()
	if speed_boost_active != previous:
		belt_speed = target_belt_speed()
	booster_bar.refresh_speed_button()


func toggle_speed() -> void:
	if finished or timed_round or get_tree().paused or speed_access == Progress.SpeedAccess.LOCKED:
		return
	if not Progress.can_use_speed_boost():
		sync_speed_access()
		get_tree().paused = true
		show_panel("Скорость ×2", "")
		var offer := preload("res://scripts/speed_offer.gd").new()
		offer.closed.connect(func():
			offer.queue_free()
			sync_speed_access()
			UI.refresh_crystals(coins_counter)
			resume())
		result_buttons.add_child(offer)
		return
	speed_boost_active = not speed_boost_active
	belt_speed = target_belt_speed()
	Progress.set_speed_boost_enabled(speed_boost_active)
	booster_bar.refresh_speed_button()


func add_button(text: String, action: Callable, color: Color, icon: SettingsPage.Icon) -> void:
	result_buttons.add_child(SettingsPage.make_row(text, action, color, icon))


# Показывает карточку поверх игры с новым набором кнопок.
func show_panel(title: String, text: String) -> void:
	result_title.text = title
	result_text.text = text
	result_text.visible = text != ""
	for b in result_buttons.get_children():
		result_buttons.remove_child(b)
		b.queue_free()
	result_panel.open()


func update_time_label() -> void:
	var seconds := ceili(time_left)
	var urgent := seconds <= TIMER_WARNING
	# Фаза непрерывна при смене цифр и замирает на паузе.
	if urgent:
		var phase := (TIMER_WARNING - time_left) / TIMER_PULSE_PERIOD
		time_label.scale = Vector2.ONE * (1.0 + 0.065 * (1.0 - cos(TAU * phase)))
	if seconds == last_seconds:
		return
	last_seconds = seconds
	time_label.text = UI.timer_text(seconds)
	time_label.modulate = Color("ff665d") if urgent else Color.WHITE


func show_result(won: bool, reason := "Не получилось") -> void:
	if finished:
		return
	finished = true
	if Trials.active >= 0:
		if Trials.point == Choice.POINT:
			Choice.finish("clear" if won else "overflow")
		if won:
			win_sound.play()
		else:
			fail_sound.play()
		show_panel("Победа!" if won else reason, level.name)
		add_button("Ещё раз", retry, UI.GREEN, Icon.RESET)
		add_button("К диагностике" if Trials.point == Choice.POINT else "К испытаниям", go_to_menu, UI.PURPLE, Icon.BACK)
		return
	Tutorial.record_result(won)
	if tutorial:
		tutorial.hide()

	if not won:
		fail_sound.play()
		UI.vibrate(250)
		Progress.lose_life(level_index)
		result_panel.get_parent().add_child(ResultScreen.fail(ResultScreen.level_title(level_index + 1, false), retry, go_to_menu, reason))
		return
	if Tutorial.replaying:
		win_sound.play()
		if level_index + 1 < Tutorial.BASIC_LEVELS:
			show_panel("Отлично!", "Урок %d пройден" % (level_index + 1))
			add_button("Дальше", next_lesson, UI.GREEN, Icon.PLAY)
			add_button("В меню", go_to_menu, UI.PURPLE, Icon.HOME)
			return
		show_panel("Отлично!", "Тренировка пройдена")
		add_button("В меню", go_to_menu, UI.GREEN, Icon.HOME)
		return
	var awarded := Progress.complete(level_index)
	Metrika.completed(level_index + 1, level.attempt_layout, awarded)
	win_sound.play()
	UI.vibrate(120)
	var title := ResultScreen.level_title(level_index + 1, true)
	var subtitle := ResultScreen.win_subtitle(level_index + 1)
	if not awarded:
		show_panel(title, "Награда уже получена")
		add_button("В меню", claim_reward, UI.GREEN, Icon.HOME)
		return
	var gems: int = preload("res://scripts/campaign.gd").describe(level_index + 1).crystals
	result_panel.get_parent().add_child(ResultScreen.win(title, subtitle, Progress.LEVEL_REWARD, gems, claim_reward))


# Награда уже записана. Повторный тап не должен менять сцену дважды.
func claim_reward() -> void:
	if reward_claimed:
		return
	reward_claimed = true
	go_to_menu()


func show_pause() -> void:
	if finished:
		return
	get_tree().paused = true
	show_panel("Пауза", "")
	add_button("Продолжить", resume, UI.GREEN, Icon.PLAY)
	if Trials.active >= 0:
		add_button("Заново", retry, PAUSE_RETRY, Icon.RESET)
		add_button("К диагностике" if Trials.point == Choice.POINT else "К испытаниям", go_to_menu, UI.PURPLE, Icon.BACK)
	else:
		add_button("Заново", leave.bind("Заново", retry), PAUSE_RETRY, Icon.RESET)
		add_button("В меню", leave.bind("Выход", go_to_menu), UI.DANGER, Icon.HOME)
		if Progress.test_config != null and not Tutorial.replaying:
			result_buttons.add_child(SettingsPage.navigation("Сменить уровень", show_test_picker, Icon.FLAG))
	result_buttons.add_child(SettingsPage.navigation("Настройки", show_pause_settings, Icon.GEAR))


func show_pause_settings() -> void:
	show_panel("Настройки", "")
	result_buttons.add_child(SettingsPage.audio_controls())
	add_button("К паузе", show_pause, UI.PURPLE, Icon.BACK)


func show_test_picker() -> void:
	var picker := UI.TestLevelPicker.new(level_index + 1)
	show_panel("Тестовый уровень", "Уровни 1–%d" % Level.count())
	result_buttons.add_child(picker)
	add_button("Играть", switch_test_level.bind(picker), UI.GREEN, Icon.PLAY)
	add_button("Назад", show_pause, UI.PURPLE, Icon.BACK)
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
	if Tutorial.replaying or level_index < Progress.FREE_LEVELS:
		then.call()
		return
	hud.add_child(CardScreen.lose_life(action, func():
		Progress.lose_life(level_index)
		then.call(), func(): pass))


# Ещё попытка — если остались жизни, иначе на главный экран ждать новую.
func retry() -> void:
	if Trials.active >= 0 and Trials.point == Choice.POINT:
		Choice.finish("retry")
	if Progress.lives() > 0 or level_index < Progress.FREE_LEVELS:
		restart()
	else:
		go_to_menu()


func next_lesson() -> void:
	level_index += 1
	restart()


func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func resume() -> void:
	result_panel.hide()
	get_tree().paused = false


func go_to_menu() -> void:
	if Trials.active >= 0 and Trials.point == Choice.POINT:
		Choice.finish("exit")
	Trials.close()
	Tutorial.end_replay()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# Бустер: на ленте становится на одно место больше до конца уровня.
func add_belt_slot() -> void:
	belt_limit += 1
	update_belt_label()
	if not belt_badge_tween or not belt_badge_tween.is_running():
		var base := belt_badge.scale
		belt_badge_tween = belt_badge.create_tween()
		belt_badge_tween.tween_property(belt_badge, "scale", base * 1.06, 0.15)
		belt_badge_tween.tween_property(belt_badge, "scale", base, 0.2)
	if tutorial:
		tutorial.booster_used("slot")


# Бустер «перемешать»: стрелки в колонках меняются местами, высота колонок та же.
# Связанные пары остаются где стояли — иначе пара могла бы встать в одну колонку
# друг за другом и уже никогда не уехать.
func can_shuffle_columns() -> bool:
	var first: Shooter
	for col in columns:
		for s: Shooter in col:
			if not s.can_shuffle():
				continue
			if first == null:
				first = s
			elif first.color != s.color or first.ammo != s.ammo:
				return true
	return false


func shuffle_columns() -> bool:
	var free: Array[Shooter] = []
	var front := -1
	for col in columns:
		for s: Shooter in col:
			if not s.can_shuffle():
				continue
			if front < 0 and s == col.front():
				front = free.size()
			free.append(s)
	if free.size() < 2:
		return false

	# Если впереди только группы и замки, меняем порядок в глубине.
	var position_index := maxi(front, 0)
	var first := free[position_index]
	free.shuffle()
	var best := -1
	var score := -1.0
	var hits := {}
	for i in free.size():
		var candidate := free[i]
		if candidate.color == first.color and candidate.ammo == first.ammo:
			continue
		# На свободное место впереди ставим панду, которая потратит
		# наибольшую долю заряда за круг. При равенстве порядок случайный.
		var fraction := 0.0
		if front >= 0:
			if not hits.has(candidate.color):
				hits[candidate.color] = level.copy_board().simulate_lap(candidate.color, level.size * 4)
			fraction = minf(1.0, float(hits[candidate.color]) / candidate.ammo)
		if fraction > score:
			score = fraction
			best = i
	if best < 0:
		return false
	var temp := free[position_index]
	free[position_index] = free[best]
	free[best] = temp
	var k := 0
	for c in columns.size():
		for tier in columns[c].size():
			if columns[c][tier].can_shuffle():
				var s := free[k]
				k += 1
				columns[c][tier] = s
				s.column = c
				s.hop()
	layout_columns(true)
	if tutorial:
		tutorial.booster_used("shuffle")
	return true


# Бустер «любой стрелок»: следующее нажатие выбирает стрелка в любом месте колонки.
func start_picking() -> void:
	picking = true
	booster_bar.set_active("pick", true)
	if tutorial:
		tutorial.booster_used("pick")


func stop_picking() -> void:
	if tutorial:
		tutorial.picked()
	picking = false
	booster_bar.set_active("pick", false)


func pick_any(s: Shooter) -> void:
	var group := launch_order(s)
	for member in group:
		if not member.lock_id.is_empty():
			member.wiggle()
			return
	if on_belt_count() + group.size() > belt_limit:
		flash(belt_badge)
		return
	stop_picking()
	booster_bar.spend("pick", booster_bar.guided_pick)
	launch_group(group)


func flash(label: CanvasItem) -> void:
	var t := create_tween()
	label.modulate = Color.RED
	t.tween_property(label, "modulate", Color.WHITE, 0.4)
