class_name Tutorial
extends Control

const GuideCard := preload("res://scripts/guide_card.gd")
enum Step { NONE, GOAL, LAUNCH, AMMO, QUEUE, RESERVE, RETRY, TIP, INTRO, BOOST }

static var replaying := false
static var saved_profile: ConfigFile
static var lost_level := -1
static var losses := 0

var charging: Shooter

var game: Game
var bubble := GuideCard.new()
var hand := PointerHand.make()
var target: Shooter
var step := Step.NONE
var owns_pause := false
var skipped := false
var idle := 0.0
var remaining := 0.0
var booster := ""
var intro_key := ""
var launch_seen := false
var danger_frame := StyleBoxFlat.new()
var marks: Array[Vector2i] = []
var pulse := 0.0
var focus := Rect2()
var basics := false
var reserve_seen := false
var full_seen := false
var hit_area := Button.new()

static func make(for_game: Game) -> Tutorial:
	var guide := Tutorial.new()
	guide.game = for_game
	for_game.hud.add_child(guide)
	return guide

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_mode = PROCESS_MODE_ALWAYS
	mouse_filter = MOUSE_FILTER_IGNORE
	danger_frame.draw_center = false
	danger_frame.set_corner_radius_all(21)
	danger_frame.set_border_width_all(5)
	hit_area.flat = true
	hit_area.hide()
	hit_area.pressed.connect(func(): game.booster_bar.use(booster))
	add_child(hit_area)
	bubble.build(advance, skip)
	add_child(bubble)
	add_child(hand)
	hand.hide()
	bubble.hide()
	bubble.resized.connect(place)
	resized.connect(place)
	game.result_panel.visibility_changed.connect(sync_visibility)

func sync_visibility() -> void:
	visible = not skipped and not game.finished and not game.result_panel.visible and (owns_pause or not get_tree().paused)

func say(kind: Step, title: String, text: String, action := "", duration := 0.0, id := "") -> void:
	clear()
	step = kind
	remaining = duration
	owns_pause = action != "" or kind == Step.BOOST
	if owns_pause:
		get_tree().paused = true
		mouse_filter = MOUSE_FILTER_STOP
	bubble.present(title, text, action, id, kind in [Step.GOAL, Step.RESERVE, Step.BOOST])
	place()
	queue_redraw()

func clear() -> void:
	if owns_pause:
		get_tree().paused = false
	owns_pause = false
	mouse_filter = MOUSE_FILTER_IGNORE
	step = Step.NONE
	target = null
	charging = null
	hand.hide()
	hit_area.hide()
	bubble.hide()
	marks.clear()
	focus = Rect2()
	remaining = 0
	idle = 0
	queue_redraw()

func skip() -> void:
	if step == Step.BOOST:
		clear()
		start()
		return
	Progress.write("guide_skip", 1)
	skipped = true
	clear()
	hide()

func place() -> void:
	if not bubble.visible or size.x <= 0:
		return
	var top := maxf(game.header.get_global_rect().end.y, UI.header_row_center(get_viewport()) + 52) + 16
	var bottom := game.booster_bar.global_position.y - 20
	var width := minf(650, size.x - 36)
	bubble.size = Vector2(width, 0)
	var pos := top
	if step == Step.GOAL:
		var half := Vector3(Game.FIELD * 0.5, 0, Game.FIELD * 0.5)
		focus = Rect2(game.camera.unproject_position(-half), game.camera.unproject_position(half) - game.camera.unproject_position(-half)).grow(10)
		pos = focus.end.y + 22
	elif step == Step.RESERVE:
		var half := Vector3(Game.SLOT_STEP * 0.5, 0, 2.6)
		var start := game.camera.unproject_position(game.slot_position(0) - half)
		focus = Rect2(start, game.camera.unproject_position(game.slot_position(game.slots.size() - 1) + half) - start)
	elif step == Step.INTRO and intro_key == "guide_belt":
		focus = game.belt_badge.get_global_rect().grow(6)
	elif step == Step.INTRO and intro_key == "guide_timer":
		focus = game.time_label.get_parent().get_global_rect().grow(5)
	elif step == Step.BOOST:
		focus = game.booster_bar.button_of(booster).get_global_rect().grow(6)
		hit_area.position = focus.position
		hit_area.size = focus.size
		hand.position = focus.get_center()
		pos = bottom - bubble.size.y - 60
	bubble.position = Vector2((size.x - width) / 2, clampf(pos, top, maxf(top, bottom - bubble.size.y)))
	queue_redraw()

func _draw() -> void:
	if owns_pause:
		var shade := Color(0.06, 0.04, 0.19, 0.52)
		if not focus.has_area():
			draw_rect(Rect2(Vector2.ZERO, size), shade)
		else:
			draw_rect(Rect2(0, 0, size.x, focus.position.y), shade)
			draw_rect(Rect2(0, focus.end.y, size.x, size.y - focus.end.y), shade)
			draw_rect(Rect2(0, focus.position.y, focus.position.x, focus.size.y), shade)
			draw_rect(Rect2(focus.end.x, focus.position.y, size.x - focus.end.x, focus.size.y), shade)
	var alpha := 0.72 + 0.26 * sin(pulse * 5)
	if step == Step.RESERVE:
		danger_frame.border_color = Color(1, 0.3, 0.35, alpha)
		for panel in game.reserve_glow.get_children():
			draw_style_box(danger_frame, Rect2(panel.position, panel.size))
	if is_instance_valid(charging):
		var center := game.camera.unproject_position(charging.label.global_position)
		draw_arc(center, 33, 0, TAU, 28, Color(1, 0.9, 0.35, alpha), 4, true)
	for cell in marks:
		var point := game.camera.unproject_position(game.grid.cell_to_world(cell))
		var radius := Game.FIELD / game.level.size * size.x / game.camera.size * 0.55
		draw_arc(point, radius, 0, TAU, 20, Color(1, 1, 1, alpha), 3, true)

func _process(delta: float) -> void:
	sync_visibility()
	if not visible:
		return
	if is_instance_valid(target):
		hand.position = game.camera.unproject_position(target.global_position + Vector3(0.3, 0, 1))
	elif step != Step.BOOST:
		hand.hide()
	if step in [Step.RESERVE, Step.AMMO] or not marks.is_empty():
		pulse += delta
		queue_redraw()
	if game.board_cleared and step != Step.NONE:
		clear()
	if owns_pause or game.board_cleared:
		return
	if remaining > 0:
		remaining -= delta
		if remaining <= 0:
			if step == Step.AMMO:
				say(Step.QUEUE, "Открой следующий ряд", "Нажимай на панд в первом ряду, чтобы открыть следующих.", "", 4)
			else:
				clear()
	elif step == Step.NONE and Game.level_index < 5 and not game.picking and game.on_belt_count() == 0:
		idle += delta
		if idle >= 7:
			idle = 0
			suggest()

func start() -> void:
	basics = Game.level_index == 0
	launch_seen = Progress.read("guide_launch") != 0
	reserve_seen = Progress.read("guide_reserve") != 0
	if basics and not launch_seen:
		say(Step.GOAL, "Освободи поле!", "Разбей все блоки картинки. Каждая панда разбивает только блоки своего цвета.", "Начать")
	elif Game.level_index == 4:
		intro("belt", "Места на ленте", "Например, 3/5 значит, что едут три панды и осталось два места. Прибереги одно для запаса.")
	elif game.time_label and not Progress.read("guide_timer"):
		intro("timer", "Успей до нуля", "Разбей все блоки до конца отсчёта. Время пойдёт после нажатия.")
	elif game.level.difficulty > 0:
		intro("hard", "Сложный уровень", "Проверь цвета по краям и оставь место для связок. Сначала используй запас.")

	if step == Step.NONE and not replaying and lost_level == Game.level_index and losses >= 2:
		for id in game.booster_bar.buttons:
			if Progress.boosters(id) > 0:
				say(Step.TIP, "Попробуй бустер", BoosterBar.hint(id), "", 4, id)
				break

static func record_result(won: bool) -> void:
	if replaying:
		return
	if lost_level != Game.level_index:
		losses = 0
	lost_level = Game.level_index
	losses = 0 if won else losses + 1

func intro(key: String, heading: String, message: String) -> void:
	intro_key = "guide_" + key
	if Progress.read(intro_key) == 0:
		say(Step.INTRO, heading, message, "Понятно")

func advance() -> void:
	match step:
		Step.GOAL:
			clear()
			suggest()
		Step.RESERVE:
			Progress.write("guide_reserve", 1)
			var panda := target
			say(Step.RETRY, "Ещё один круг", "Нажми на панду в запасе, чтобы вернуть её на ленту.", "", 6)
			point(panda)
		Step.INTRO:
			Progress.write(intro_key, 1)
			clear()

func point(panda: Shooter) -> void:
	target = panda
	hand.visible = is_instance_valid(panda)

func suggest() -> void:
	var free := game.belt_limit - game.on_belt_count()
	if free <= 0:
		return
	var candidates: Array[Shooter] = []
	for panda in game.slots:
		if panda and panda.state == Shooter.State.IN_SLOT:
			candidates.append(panda)
	for column in game.columns:
		if not column.is_empty():
			candidates.append(column[0])
	for panda in candidates:
		var group: Array[Shooter] = [panda]
		group.append_array(panda.linked)
		if group.size() > free or not group.all(func(member): return game.can_go(member, group)):
			continue
		var exposed: Array[Vector2i] = []
		for cell in game.level.lane_fronts:
			if cell.x >= 0 and game.level.get_cell(cell.x, cell.y) == panda.color and not exposed.has(cell):
				exposed.append(cell)
		if not exposed.is_empty():
			say(Step.LAUNCH, "Начни с края", "Выбери панду цвета крайних блоков. Она разобьёт их сама.", "", 7)
			marks = exposed
			point(panda)
			return

func shooter_sent(s: Shooter) -> void:
	if skipped:
		return
	if step in [Step.AMMO, Step.QUEUE]:
		return
	var returning := step == Step.RETRY and s == target
	clear()
	if basics and not launch_seen:
		launch_seen = true
		Progress.write("guide_launch", 1)
		say(Step.AMMO, "Смотри на число", "Число над пандой — заряды. На каждый блок уходит один.", "", 3.5)
		charging = s
	elif returning:
		say(Step.TIP, "Отлично!", "Место освободилось. Теперь попробуй закончить картинку самостоятельно.", "", 3)

func belt_full() -> void:
	if not skipped and not full_seen and Game.level_index < 5 and step != Step.AMMO:
		full_seen = true
		say(Step.TIP, "Лента заполнена", "Все места заняты. Подожди, пока одна из панд закончит круг.", "", 3)

func landed_in_slot(s: Shooter) -> void:
	if skipped or Game.level_index >= 5 or owns_pause or game.finished or game.board_cleared:
		return
	var missed := s.ammo == s.lap_ammo
	var free := game.slots.count(null)
	if not reserve_seen:
		reserve_seen = true
		say(Step.RESERVE, "Береги места в запасе", "Сюда возвращаются панды с зарядами. Если следующей негде встать, уровень проигран.", "Понятно")
		target = s
	elif free <= 1:
		say(Step.TIP, "Запас заполнен!" if free == 0 else "Одно свободное место!", "Отправь панду из запаса, пока не вернулась следующая.", "", 4)
	elif missed:
		say(Step.TIP, "Цвет пока закрыт", "За круг не ушло ни одного заряда. Попробуй цвет, который виден с края.", "", 4)

func booster_hint(id: String) -> void:
	booster = id
	say(Step.BOOST, "Попробуй бустер", BoosterBar.hint(id), "", 0, id)
	hit_area.show()
	hand.show()

func booster_used(id: String) -> void:
	if step != Step.BOOST or booster != id:
		return
	clear()
	start()
	if owns_pause:
		return
	var message := "Теперь на ленте %d мест!" % game.belt_limit
	if id == "pick":
		message = "Нажми на любую панду в очереди, даже в самом дальнем ряду."
	elif id == "shuffle":
		message = "Панды поменялись местами. Посмотри, кто теперь впереди!"
	say(Step.TIP, "Твой ход", message, "", 4, id)

func picked() -> void:
	if not owns_pause:
		clear()

# Изолируем тренировку от настоящего прогресса и от тестового профиля.
static func begin_replay() -> void:
	if replaying:
		return
	saved_profile = Progress.test_config
	Progress.test_config = ConfigFile.new()
	replaying = true

static func end_replay() -> void:
	if replaying:
		Progress.test_config = saved_profile
		saved_profile = null
		replaying = false
