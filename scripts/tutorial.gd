class_name Tutorial
extends Control

const GuideCard := preload("res://scripts/guide_card.gd")
enum Step { NONE, GOAL, LAUNCH, QUEUE, RESERVE, RETRY, TIP, INTRO, BOOST, PRACTICE }

const Campaign = preload("res://scripts/campaign.gd")
const Targets = preload("res://scripts/lesson_targets.gd")
const PRACTICE := ["durability", "keys", "gates", "generators", "hidden_blocks", "snake", "quad", "walls", "egg_boxes", "quint", "pipes", "ice"]
const BASIC_LEVELS := 3
const MESSAGES := {
	"durability": ["Прочный блок", "Число на блоке показывает, сколько попаданий осталось. Выбери панду того же цвета."],
	"keys": ["Ключ и замок", "Расчисти прямой путь от края поля к ключу. Он сам откроет замок на панде."],
	"gates": ["Ворота", "Попадай в полосатые ворота пандой их цвета. Они отступят и откроют путь к блокам."],
	"generators": ["Генератор", "Генератор восполняет блоки своего цвета. Исчерпай запас, затем разбей оставшиеся блоки."],
	"hidden_blocks": ["Скрытый блок", "Открой прямой путь от ленты к знаку «?». Тогда увидишь цвет блока."],
	"snake": ["Змея", "Попади в любой сегмент пандой того же цвета. Змея отступит на шаг к гнезду."],
	"quad": ["Четыре подруги", "Освободи четыре места на ленте. Когда вся четвёрка впереди, нажми на любую из них."],
	"walls": ["Стена", "Деревянная стена закрывает путь с одной стороны. Выбери панду, которая попадёт в блок с другой."],
	"egg_boxes": ["Коробка с яйцами", "Попади в яйцо его цветом дважды. Первый удар оставит трещину, второй разобьёт скорлупу."],
	"quint": ["Пять подруг", "Освободи пять мест на ленте и выведи всю пятёрку вперёд. Нажми на любую из них."],
	"pipes": ["Труба", "Освободи колонку перед трубой. Из неё выйдет новая панда. Число показывает, сколько ещё внутри."],
	"ice": ["Лёд", "Разбивай блоки вокруг ледника. Каждый снимает единицу прочности. При нуле лёд расколется."],
	"hidden": ["Кто под вопросом?", "Цвет панды откроется в первом ряду. Отправь панду перед ней."],
	"pair": ["Едут вдвоём", "Выведи обеих панд в первый ряд. Нажми на любую из них, когда на ленте есть два места."],
	"timer": ["Успей до нуля", "Разбей все блоки до конца отсчёта. Время пойдёт после нажатия."],
	"triple": ["Три подруги", "Освободи путь всей тройке. Им нужны три места на ленте и столько же в запасе, если вернутся."],
	"deep_queue": ["Загляни на ход вперёд", "Посмотри на вторую панду в колонке. Отправь первую, чтобы вторая вышла вперёд. Оставь место в запасе."],
}

static func replay_entries() -> Array:
	var entries := [[1, "Основы"]]
	var names := {"extra_slot":"Место на ленте", "pick":"Выбор панды", "shuffle":"Перемешивание"}
	for number in range(BASIC_LEVELS + 1, Level.count() + 1):
		var key := Campaign.lesson_at(number)
		if key.is_empty():
			continue
		var title: String = names[key] if names.has(key) else MESSAGES[key][0]
		entries.append([number, "%d · %s" % [number, title]])
	return entries


static func has_lesson(index: int, lesson := "") -> bool:
	if lesson.is_empty():
		lesson = Campaign.lesson_at(index + 1)
	return (index < BASIC_LEVELS or MESSAGES.has(lesson)) and not Progress.read("guide_" + lesson)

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
	hit_area.button_down.connect(UI.play_click.bind(hit_area))
	hit_area.pressed.connect(func():
		if step == Step.PRACTICE and is_instance_valid(target):
			game.send_to_belt(target)
		elif step == Step.BOOST:
			game.booster_bar.use(booster))
	add_child(hit_area)
	bubble.build(advance, skip)
	add_child(bubble)
	add_child(hand)
	hand.hide()
	bubble.hide()
	bubble.resized.connect(place)
	resized.connect(place)
	# Высота шапки с таймером становится известна после раскладки контейнера.
	game.header.sort_children.connect(place, CONNECT_DEFERRED)
	game.result_panel.visibility_changed.connect(sync_visibility)

func sync_visibility() -> void:
	visible = not skipped and not game.finished and not game.result_panel.visible and (owns_pause or not get_tree().paused)

func say(kind: Step, title: String, text: String, action := "", duration := 0.0, id := "") -> void:
	clear()
	step = kind
	remaining = duration
	owns_pause = action != "" or kind in [Step.BOOST, Step.PRACTICE]
	if owns_pause:
		get_tree().paused = true
		mouse_filter = MOUSE_FILTER_STOP
	bubble.present(title, text, action, id, kind in [Step.GOAL, Step.RESERVE, Step.BOOST, Step.INTRO, Step.PRACTICE])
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
	hand.rotation = 0.0
	hit_area.hide()
	bubble.hide()
	marks.clear()
	focus = Rect2()
	remaining = 0
	idle = 0
	queue_redraw()

func skip() -> void:
	if step in [Step.INTRO, Step.PRACTICE] and intro_key.trim_prefix("guide_") in PRACTICE:
		Progress.write(intro_key, 1)
		clear()
		return
	if step == Step.BOOST:
		clear()
		start()
		return
	Progress.write("guide_skip", 1)
	skipped = true
	clear()
	hide()

func place() -> void:
	if not is_inside_tree() or not bubble.visible or size.x <= 0:
		return
	var header_bottom := game.header.global_position.y + maxf(game.header.size.y, game.header.get_combined_minimum_size().y)
	var top := maxf(header_bottom, UI.header_row_center(get_viewport()) + 52) + 16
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
	elif step == Step.INTRO and intro_key == "guide_charges" and is_instance_valid(charging):
		var center := game.camera.unproject_position(charging.label.global_position)
		focus = Rect2(center - Vector2(48, 48), Vector2(96, 96))
	elif step == Step.INTRO and intro_key == "guide_deep_queue":
		for column in game.columns:
			if column.size() < 2 or column[0].color == column[1].color:
				continue
			var first := game.camera.unproject_position(column[0].global_position)
			var second := game.camera.unproject_position(column[1].global_position)
			var row := second.y - first.y
			focus = Rect2(first - Vector2(row * 0.5, row * 0.8), Vector2(row, row * 2))
			break
	elif step == Step.INTRO and intro_key == "guide_belt":
		focus = game.belt_badge.get_global_rect().grow(6)
	elif step == Step.INTRO and intro_key == "guide_timer":
		focus = game.time_label.get_parent().get_global_rect().grow(5)
	elif step == Step.INTRO:
		focus = Targets.frame(game, intro_key.trim_prefix("guide_"))
	elif step == Step.PRACTICE and is_instance_valid(target):
		focus = Targets.around(game, target.global_position, Game.BIG)
		focus = focus.expand(game.camera.unproject_position(target.label.global_position) - Vector2.DOWN * 26)
		hit_area.position = focus.position
		hit_area.size = focus.size
	elif step == Step.BOOST:
		focus = game.booster_bar.button_of(booster).get_global_rect().grow(6)
		hit_area.position = focus.position
		hit_area.size = focus.size
		hand.position = focus.get_center()
		pos = bottom - bubble.size.y - 60
	if step == Step.INTRO and focus.has_area() and focus.position.y < top + bubble.size.y + 12:
		var field_bottom := game.camera.unproject_position(Vector3(0, 0, Game.FIELD * 0.5)).y
		var queue_top := game.camera.unproject_position(game.column_position(0, 0)).y - 96
		pos = maxf(focus.end.y + 18, minf(field_bottom + 16, queue_top - bubble.size.y))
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
	if step in [Step.INTRO, Step.PRACTICE] and focus.has_area():
		danger_frame.border_color = Color(1, 0.90, 0.35, 0.95)
		draw_style_box(danger_frame, focus)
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
	if step == Step.PRACTICE and is_instance_valid(target):
		# Указываем сбоку, чтобы ладонь не закрывала кнопки бустеров.
		var side := 1.0 if focus.get_center().x < size.x * 0.5 else -1.0
		hand.rotation = -side * PI / 2.0 + 0.35
		hand.position = focus.get_center() + Vector2(side * focus.size.x * 0.4, 0)
	elif is_instance_valid(target):
		hand.position = game.camera.unproject_position(target.global_position + Vector3(0.3, 0, 1))
	elif step != Step.BOOST:
		hand.hide()
	if step == Step.RESERVE or is_instance_valid(charging) or not marks.is_empty():
		pulse += delta
		queue_redraw()
	if game.board_cleared and step != Step.NONE:
		clear()
	if owns_pause or game.board_cleared:
		return
	if remaining > 0:
		remaining -= delta
		if remaining <= 0:
			clear()
	elif step == Step.NONE and Game.level_index < BASIC_LEVELS and not game.picking and game.on_belt_count() == 0:
		idle += delta
		if idle >= 7:
			idle = 0
			suggest()

func start() -> void:
	basics = Game.level_index == 0
	launch_seen = Progress.read("guide_launch") != 0
	reserve_seen = Progress.read("guide_reserve") != 0
	var lesson := game.level.lesson_id()
	if not has_lesson(game.level.index, lesson):
		return
	match lesson:
		"launch":
			say(Step.GOAL, "Очисти поле!", "Панда разбивает блоки своего цвета по краям картинки. Убери их все!", "Начать")
		"charges":
			var panda: Shooter = game.columns[0].front()
			intro(lesson, "Сколько зарядов?", "Число над пандой — её заряды. За каждый разбитый блок уходит один заряд.")
			charging = panda
			place()
		"reserve":
			# Колонки при повторе меняются местами. Ищем ход с остатком зарядов.
			for column in game.columns:
				var panda: Shooter = column.front()
				var sim := game.level.copy_board()
				var hits := sim.simulate_lap(panda.color, panda.ammo)
				if hits > 0 and hits < panda.ammo:
					say(Step.LAUNCH, "Куда вернётся панда?", "Отправь эту панду. После круга у неё останутся заряды.", "", 9)
					point(panda)
					return
		_:
			if MESSAGES.has(lesson):
				intro(lesson, MESSAGES[lesson][0], MESSAGES[lesson][1])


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
			if not game.level.lane_fronts.any(func(cell): return cell.x >= 0 and game.level.get_cell(cell.x, cell.y) == panda.color):
				say(Step.TIP, "Открой её цвет", "Сначала убери соседние блоки. Когда цвет появится с края, нажми на панду в запасе.", "", 6)
				return
			say(Step.RETRY, "Ещё один круг", "Нажми на панду в запасе, чтобы вернуть её на ленту.", "", 6)
			point(panda)
		Step.INTRO:
			var key := intro_key.trim_prefix("guide_")
			if key in PRACTICE:
				var panda := Targets.action(game, key)
				if panda:
					say(Step.PRACTICE, "Твой ход", "Нажми на выделенную панду.")
					point(panda)
					hit_area.show()
					place()
					return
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
	if step == Step.QUEUE:
		return
	if step == Step.PRACTICE and s == target:
		Progress.write(intro_key, 1)
	var returning := step == Step.RETRY and s == target
	clear()
	if basics and not launch_seen:
		launch_seen = true
		Progress.write("guide_launch", 1)
		say(Step.QUEUE, "Открой следующий ряд", "Выбирай панд из первого ряда. За каждой ждёт следующая.", "", 4)
	elif returning:
		say(Step.TIP, "Отлично!", "Место освободилось. Теперь попробуй закончить картинку самостоятельно.", "", 3)

func explain_reservation() -> void:
	if not skipped and not owns_pause:
		intro("busy_reserve", "Место занято", "На загруженной ленте панда из запаса сохраняет место. Цветная цифра показывает, сколько попаданий его освободит.")


func belt_full() -> void:
	if not skipped and not full_seen and Game.level_index < 5:
		full_seen = true
		say(Step.TIP, "Лента заполнена", "Все места заняты. Подожди, пока одна из панд закончит круг.", "", 3)

func landed_in_slot(s: Shooter) -> void:
	if game.level.lesson_id() != "reserve":
		return
	if skipped or Game.level_index >= 5 or owns_pause or game.finished or game.board_cleared:
		return
	var missed := s.ammo == s.lap_ammo
	var free := game.free_reserve_slots()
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
		message = "Выбери панду без замка. Если она в связке, поедет вся группа."
	elif id == "shuffle":
		message = "Панды поменялись местами. Посмотри, кто теперь впереди!"
	say(Step.TIP, "Твой ход", message, "", 4, id)

func picked() -> void:
	if not owns_pause:
		clear()

# Изолируем тренировку от настоящего прогресса и от тестового профиля.
static func begin_replay(number := 1) -> void:
	if replaying:
		return
	saved_profile = Progress.test_config
	Progress.test_config = ConfigFile.new()
	# В тренировке оставляем окно подарка только для выбранного бустера.
	for kind in BoosterBar.KINDS:
		if Campaign.unlock_at(kind.lesson) < number:
			Progress.take_booster_gift(kind.id)
	replaying = true

static func end_replay() -> void:
	if replaying:
		Progress.test_config = saved_profile
		saved_profile = null
		replaying = false
