class_name BoosterBar
extends HBoxContainer

# Панель бустеров внизу экрана игры (появляется с Game.BOOSTERS_FROM-го уровня).
# Каждый бустер открывается со своего уровня, до этого его ячейка под замком.
# Бустеры можно применять, пока есть заряды. Кончились — можно купить (Progress.BOOSTER_PRICE).

const COLOR := Color("2f8ff0")
const LOCKED := Color("3a3f6b")
const BADGE := Color("1b4fc4")
const BADGE_EMPTY := Color("4cc46a")
const SIZE := Vector2(124, 124)

# id — какой бустер, level — с какого уровня (с единицы); до него ячейка под замком.
const KINDS := [
	{"id": "slot", "level": 3},
	{"id": "pick", "level": 9},
	{"id": "shuffle", "level": 15},
]

const ICONS := {
	"slot": preload("res://assets/boosters/slot.png"),
	"pick": preload("res://assets/boosters/pick.png"),
	"shuffle": preload("res://assets/boosters/shuffle.png"),
}

var game: Game
var buttons := {}  # id -> {button, badge, label}
var active_tween: Tween
var speed_button: Button


static func make(for_game: Game) -> BoosterBar:
	var bar := BoosterBar.new()
	bar.game = for_game
	bar.build()
	return bar


static func unlocked(kind: Dictionary, level_index: int) -> bool:
	return kind.id != "" and level_index + 1 >= kind.level


static func caption(id: String) -> String:
	match id:
		"slot":
			return "+1 место на ленте"
		"pick":
			return "Выбери любую пушку\nв очереди"
	return "Перемешивает пушки\nв колонках"


static func hint(id: String) -> String:
	match id:
		"slot":
			return "Используй бустер, чтобы добавить\nодно место на ленту!"
		"pick":
			return "Используй бустер, чтобы выбрать\nлюбую пушку в очереди!"
	return "Используй бустер, чтобы перемешать\nпушки в колонках!"


static func draw_icon(id: String, c: CanvasItem, center: Vector2, r: float) -> void:
	var icon: Texture2D = ICONS[id]
	UI.draw_centered_icon(c, icon, center, r * 2.0)


func build() -> void:
	add_theme_constant_override("separation", 22)
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BEGIN
	offset_bottom = -28
	offset_top = offset_bottom - SIZE.y

	if game.level_index >= Game.BOOSTERS_FROM:
		for kind in KINDS:
			if unlocked(kind, game.level_index):
				add_child(make_booster(kind.id))
			else:
				add_child(make_locked(kind.level))
	if game.speed_boost_available:
		speed_button = make_speed_booster()
		add_child(speed_button)
		refresh_speed_button()
	refresh()


func make_speed_booster() -> Button:
	var button := UI.button("", COLOR, game.toggle_speed, SIZE, 36, 30)
	button.process_mode = Node.PROCESS_MODE_PAUSABLE
	button.draw.connect(func():
		var center := SIZE / 2.0 - Vector2(0, 15)
		var tint := Color.WHITE if game.speed_boost_active else Color("98c5ff")
		UI.draw_centered_icon(button, UI.SPEED_ICON, center, 72.0, tint)
		var font := UI.number_font()
		var value := "×2" if game.speed_boost_active else "×1"
		button.draw_string_outline(font, Vector2(0, 98), value, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 33, 7, ResultScreen.OUTLINE)
		button.draw_string(font, Vector2(0, 98), value, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 33, Color.WHITE))
	return button


func refresh_speed_button() -> void:
	speed_button.accessibility_name = "Скорость ×2" if game.speed_boost_active else "Скорость ×1"
	speed_button.queue_redraw()


func make_booster(id: String) -> Button:
	var b := UI.button("", COLOR, use.bind(id), SIZE, 36, 30)
	# Значок — Node2D: он «дышит», пока бустер ждёт цель, а контролы при этом дёргаются по пикселям.
	var icon := Node2D.new()
	icon.position = SIZE / 2.0 - Vector2(0, 6)
	icon.draw.connect(func(): draw_icon(id, icon, Vector2.ZERO, 40.0))
	b.add_child(icon)

	# Кружок со счётчиком в правом нижнем углу; пусто — зелёный плюс.
	var badge := Control.new()
	badge.position = SIZE - Vector2(14, 14)
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.draw.connect(func():
		var empty := Progress.boosters(id) == 0
		badge.draw_circle(Vector2.ZERO, 26, ResultScreen.OUTLINE)
		badge.draw_circle(Vector2.ZERO, 22, BADGE_EMPTY if empty else BADGE))
	b.add_child(badge)
	var label := UI.label("", 30)
	label.add_theme_color_override("font_outline_color", ResultScreen.OUTLINE)
	label.add_theme_constant_override("outline_size", 8)
	label.size = Vector2(52, 52)
	label.position = Vector2(-26, -28)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(label)
	buttons[id] = {"button": b, "icon": icon, "badge": badge, "label": label}
	return b


func make_locked(level: int) -> Button:
	var b := UI.button("", LOCKED, Callable(), SIZE, 36, 30)
	b.disabled = true
	var lock := Control.new()
	lock.position = Vector2(SIZE.x / 2.0, 46)
	lock.mouse_filter = MOUSE_FILTER_IGNORE
	lock.draw.connect(func(): draw_lock(lock))
	b.add_child(lock)
	var l := UI.label("Ур. %d" % level, 26)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	l.size = Vector2(SIZE.x, 30)
	l.position = Vector2(0, 76)
	b.add_child(l)
	return b


# Первый бустер, который уже открыт, но ещё не подарен.
func next_gift() -> String:
	for id in buttons:
		if not Progress.booster_gift_taken(id):
			return id
	return ""


func refresh() -> void:
	for id in buttons:
		var count := Progress.boosters(id)
		buttons[id].label.text = str(count) if count > 0 else "+"
		buttons[id].badge.queue_redraw()


func button_of(id: String) -> Button:
	return buttons[id].button


func center_of(id: String) -> Vector2:
	var b := button_of(id)
	return b.global_position + b.size / 2.0


func use(id: String) -> void:
	var b := button_of(id)
	if game.finished:
		shake(b)
		return
	if Progress.boosters(id) <= 0:
		offer(id)
		return
	match id:
		"slot":
			spend(id)
			game.add_belt_slot()
		"shuffle":
			spend(id)
			game.shuffle_columns()
		"pick":
			# Второе нажатие — передумал выбирать. Бустер тратится, только когда стрелка выбрали.
			if game.picking:
				game.stop_picking()
			else:
				game.start_picking()


# Бустеров этого вида нет — предлагаем купить. Купленный добавляется к счётчику,
# а применяется, как обычно, нажатием на бустер.
func offer(id: String) -> void:
	game.get_tree().paused = true
	game.hud.add_child(CardScreen.buy_booster(id, func():
		game.get_tree().paused = false
		if Progress.buy_booster(id):
			game.update_coins_label()
			refresh()
			bump(buttons[id].badge), func(): game.get_tree().paused = false))


# Кружок со счётчиком подпрыгивает, чтобы было видно, что бустер прибавился.
func bump(badge: Control) -> void:
	var t := badge.create_tween()
	t.tween_property(badge, "scale", Vector2.ONE * 1.5, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(badge, "scale", Vector2.ONE, 0.2)


func spend(id: String) -> void:
	Progress.use_booster(id)
	refresh()


# Бустер ждёт, пока игрок выберет цель: кнопка «дышит».
func set_active(id: String, on: bool) -> void:
	var icon: Node2D = buttons[id].icon
	if active_tween:
		active_tween.kill()
		active_tween = null
	icon.scale = Vector2.ONE
	if on:
		active_tween = icon.create_tween().set_loops()
		active_tween.tween_property(icon, "scale", Vector2.ONE * 1.18, 0.35).set_trans(Tween.TRANS_SINE)
		active_tween.tween_property(icon, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_SINE)


func shake(c: Control) -> void:
	c.pivot_offset = c.size / 2.0
	var t := c.create_tween()
	for x in [8.0, -8.0, 5.0, 0.0]:
		t.tween_property(c, "rotation", deg_to_rad(x), 0.05)


# ---------- Рисование ----------

static func draw_lock(c: Control) -> void:
	var o := ResultScreen.OUTLINE
	c.draw_arc(Vector2(0, -6), 13, PI, TAU, 16, o, 12, true)
	c.draw_arc(Vector2(0, -6), 13, PI, TAU, 16, Color("c9d2ee"), 6, true)
	var body := StyleBoxFlat.new()
	body.bg_color = Color("bdabf9")
	body.border_color = o
	body.set_border_width_all(4)
	body.set_corner_radius_all(8)
	c.draw_style_box(body, Rect2(-20, -8, 40, 32))
	c.draw_line(Vector2(-12, -1), Vector2(-4, -1), Color("edddff"), 3, true)
	c.draw_circle(Vector2(0, 6), 4, o, true, -1.0, true)
