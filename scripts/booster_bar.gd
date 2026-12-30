class_name BoosterBar
extends HBoxContainer

# Панель бустеров внизу экрана игры с первого уровня.
# Каждый бустер открывается со своего уровня, до этого его ячейка под замком.
# Когда заряды закончились, плюс открывает предложение купить один заряд.

const SHOP := preload("res://scenes/shop.tscn")

const FACE := Color("35baff")
const FAST_FACE := Color("ffa536")
const FAST_ARROW := Color("ef303e")
const LOCKED := Color("737780")
const BADGE := Color("543894")
const BADGE_EMPTY := Color("35cb60")
const SIZE := Vector2(104, 104)

const KINDS := [
	{"id": "slot", "lesson": "extra_slot"},
	{"id": "pick", "lesson": "pick"},
	{"id": "shuffle", "lesson": "shuffle"},
]

var artwork := ButtonArt.new()
var game: Game
# Подсказка исчезает до выбора панды. Сохраняем источник до списания.
var guided_pick := false
var buttons := {}  # id -> {button, badge, label}
var active_tween: Tween
var speed_button: Button
var offer_minutes := 0


static func make(for_game: Game) -> BoosterBar:
	var bar := BoosterBar.new()
	bar.game = for_game
	bar.build()
	return bar



static func caption(id: String) -> String:
	match id:
		"slot":
			return "+1 место на ленте"
		"pick":
			return "Выбери панду\nиз любого ряда"
	return "Перемешивает панд\nв колонках"


static func hint(id: String) -> String:
	match id:
		"slot":
			return "Нажми, чтобы добавить место на ленте до конца уровня."
		"pick":
			return "Нажми и выбери панду из любого ряда. Повторное нажатие отменит выбор."
	return "Нажми, чтобы перемешать очередь. Связки и панды под замком останутся на месте."


static func draw_icon(id: String, c: CanvasItem, center: Vector2, r: float) -> void:
	match id:
		"slot":
			draw_slot_icon(c, center, r)
		"pick":
			draw_pick_icon(c, center, r)
		"shuffle":
			draw_shuffle_icon(c, center, r)


func build() -> void:
	add_child(artwork, false, Node.INTERNAL_MODE_BACK)
	add_theme_constant_override("separation", 34)
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BEGIN
	offset_bottom = -16
	offset_top = offset_bottom - SIZE.y

	var schedule := preload("res://scripts/campaign.gd")
	for kind in KINDS:
		var unlock_level: int = schedule.unlock_at(kind.lesson, game.level.revised_through)
		if game.level_index + 1 >= unlock_level:
			add_child(make_booster(kind.id))
		else:
			add_child(make_locked(unlock_level))
	if game.speed_access != Progress.SpeedAccess.LOCKED:
		speed_button = make_speed_booster()
		add_child(speed_button)
		refresh_speed_button()
	refresh()


func disc_color(b: Button) -> Color:
	if b.disabled:
		return LOCKED
	if b == speed_button and game.speed_access == Progress.SpeedAccess.EXPIRED:
		return LOCKED
	return FAST_FACE if b == speed_button and game.speed_boost_active else FACE


func make_disc(action: Callable) -> Button:
	var b := UI.disc_button(SIZE.x, action)
	var color := FACE if action.is_valid() else LOCKED
	artwork.stamp(b, SIZE / 2.0, color, UI.draw_disc.bind(color, Vector2.ZERO, SIZE.x))
	return b


func shows_double_speed() -> bool:
	if game.timed_round:
		return game.belt_speed >= Game.SPEED * Game.ENDGAME_BOOST
	return game.speed_boost_active


func speed_multiplier_text() -> String:
	return "×2" if shows_double_speed() else "×1"


func make_speed_booster() -> Button:
	# Цвет скорости меняется прямо во время игры.
	var button := UI.disc_button(SIZE.x, game.toggle_speed)
	button.process_mode = Node.PROCESS_MODE_PAUSABLE
	button.draw.connect(func():
		UI.draw_disc(button, disc_color(button), SIZE / 2.0, SIZE.x)
		for x in [25, 50]:
			var arrow := PackedVector2Array([Vector2(x, 21), Vector2(x+13, 21),
				Vector2(x+28, 36), Vector2(x+13, 51), Vector2(x, 51), Vector2(x+13, 36)])
			UI.smooth_polygon(button, arrow, ResultScreen.OUTLINE, 8)
			UI.smooth_polygon(button, arrow, FAST_ARROW if game.speed_boost_active else Color("fff7ec"), 2)
			button.draw_line(Vector2(x+4, 24), Vector2(x+12, 24), Color.WHITE, 3, true)
		var font := UI.number_font()
		var value := speed_multiplier_text()
		var font_size := 29
		if not game.timed_round and game.speed_access == Progress.SpeedAccess.READY:
			value = "%d мин" % offer_minutes
			font_size = 21
		if not game.timed_round and game.speed_access == Progress.SpeedAccess.EXPIRED:
			button.draw_set_transform(Vector2(51, 74), 0, Vector2.ONE * 0.6)
			draw_lock(button)
			button.draw_set_transform(Vector2.ZERO)
			return
		button.draw_string_outline(font, Vector2(0, 82), value, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, font_size, 7, ResultScreen.OUTLINE)
		button.draw_string(font, Vector2(0, 82), value, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, font_size, Color.WHITE))
	return button


func refresh_speed_button() -> void:
	speed_button.disabled = game.timed_round
	var label := "Скорость " + speed_multiplier_text()
	if game.timed_round:
		if shows_double_speed():
			label += ". Автоматическое ускорение последних пяти панд."
		else:
			label += ". На уровне с таймером последние пять панд ускоряются автоматически."
	elif game.speed_access == Progress.SpeedAccess.READY:
		offer_minutes = Progress.speed_minutes()
		label = "Включить ускорение на %d мин" % offer_minutes
	elif game.speed_access == Progress.SpeedAccess.EXPIRED:
		label = "Купить ускорение за %d кристаллов" % Progress.SPEED_PRICE
	speed_button.accessibility_name = label
	speed_button.tooltip_text = label if game.timed_round else ""
	speed_button.queue_redraw()


func make_booster(id: String) -> Button:
	var b := make_disc(use.bind(id))
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	b.accessibility_name = caption(id)
	# Значок — Node2D: он «дышит», пока бустер ждёт цель, а контролы при этом дёргаются по пикселям.
	var icon := Node2D.new()
	icon.position = SIZE / 2.0 - Vector2(0, 6)
	artwork.stamp(icon, Vector2.ZERO, id, func(c): draw_icon(id, c, Vector2.ZERO, 34.0))
	b.add_child(icon)

	# Кружок со счётчиком в правом нижнем углу; пусто — зелёный плюс.
	var badge := Control.new()
	badge.position = SIZE - Vector2(16, 16)
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.draw.connect(func():
		var empty := Progress.boosters(id) == 0
		badge.draw_circle(Vector2.ZERO, 26, ResultScreen.OUTLINE)
		var color := BADGE_EMPTY if empty else BADGE
		badge.draw_circle(Vector2.ZERO, 22, color.lightened(0.55), true, -1, true)
		badge.draw_circle(Vector2.DOWN, 19, color, true, -1, true))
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
	var b := make_disc(Callable())
	b.disabled = true
	var lock := Control.new()
	lock.position = Vector2(SIZE.x / 2.0, 36)
	lock.mouse_filter = MOUSE_FILTER_IGNORE
	artwork.stamp(lock, Vector2.ZERO, "lock", draw_lock.bind(true))
	b.add_child(lock)
	var l := UI.label("Ур. %d" % level, 23)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.size = Vector2(SIZE.x, 30)
	l.position = Vector2(0, 55)
	b.accessibility_name = l.text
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
	if game.finished or game.board_cleared or (id == "shuffle" and not game.can_shuffle_columns()):
		shake(b)
		return
	if Progress.boosters(id) <= 0:
		offer(id)
		return
	var guided := game.tutorial != null and game.tutorial.step == Tutorial.Step.BOOST and game.tutorial.booster == id
	match id:
		"slot":
			game.add_belt_slot()
			spend(id, guided)
		"shuffle":
			if game.shuffle_columns():
				spend(id, guided)
			else:
				shake(b)
		"pick":
			# Второе нажатие — передумал выбирать. Бустер тратится, только когда стрелка выбрали.
			if game.picking:
				game.stop_picking()
			else:
				guided_pick = guided
				game.start_picking()


# Бустеров этого вида нет — предлагаем купить. Купленный добавляется к счётчику,
# а применяется, как обычно, нажатием на бустер.
func offer(id: String) -> void:
	if game.get_tree().paused:
		return
	game.get_tree().paused = true
	game.hud.add_child(CardScreen.buy_booster(id, purchase.bind(id), finish_offer))


func purchase(id: String) -> void:
	if Progress.buy_booster(id):
		finish_offer()
		bump(buttons[id].badge)
		return
	# Магазин остаётся в том же раунде. Между окнами не запускаем ленту и таймер.
	var shop := SHOP.instantiate()
	shop.return_to_game = finish_offer
	game.hud.add_child(shop)


func finish_offer() -> void:
	game.update_coins_label()
	refresh()
	game.get_tree().paused = false


# Кружок со счётчиком подпрыгивает, чтобы было видно, что бустер прибавился.
func bump(badge: Control) -> void:
	var t := badge.create_tween()
	t.tween_property(badge, "scale", Vector2.ONE * 1.5, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(badge, "scale", Vector2.ONE, 0.2)


func spend(id: String, guided: bool) -> void:
	Progress.use_booster(id)
	refresh()
	if not guided:
		Metrika.booster(id, game.level.index + 1)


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

static func draw_lock(c: Control, gray := false) -> void:
	var o := ResultScreen.OUTLINE
	c.draw_arc(Vector2(0, -6), 13, PI, TAU, 16, o, 12, true)
	c.draw_arc(Vector2(0, -6), 13, PI, TAU, 16, Color("eceff2") if gray else Color("c9d2ee"), 6, true)
	var body := StyleBoxFlat.new()
	body.bg_color = Color("d9dce2") if gray else Color("bdabf9")
	body.border_color = o
	body.set_border_width_all(4)
	body.set_corner_radius_all(8)
	c.draw_style_box(body, Rect2(-20, -8, 40, 32))
	c.draw_line(Vector2(-12, -1), Vector2(-4, -1), Color("edddff"), 3, true)
	c.draw_circle(Vector2(0, 5), 4, o, true, -1.0, true)
	c.draw_line(Vector2(0, 6), Vector2(0, 13), o, 4, true)


# Единый размер рисунка для панели, обучения и карточки подарка.
static func draw_slot_icon(c: CanvasItem, center: Vector2, r: float) -> void:
	var tile := StyleBoxFlat.new()
	tile.set_corner_radius_all(13)
	tile.set_border_width_all(4)
	tile.border_color = ResultScreen.OUTLINE
	for i in 2:
		c.draw_set_transform(center, -0.24 if i == 0 else 0.11, Vector2.ONE * r / 34.0)
		tile.bg_color = Color("fb9228") if i == 0 else Color("ffdb48")
		c.draw_style_box(tile, Rect2(-29 + i * 9, -29 + i * 9, 49, 49))
	c.draw_line(Vector2(-9, -14), Vector2(16, -14), Color("fff8be"), 3, true)
	var at := Vector2(4, 5)
	for layer in 2:
		var color := Color("913814") if layer == 0 else Color.WHITE
		var radius := 8 if layer == 0 else 5
		for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			var span := axis * 10
			c.draw_line(at - span, at + span, color, radius * 2, true)
			c.draw_circle(at - span, radius, color, true, -1, true)
			c.draw_circle(at + span, radius, color, true, -1, true)
	c.draw_set_transform(Vector2.ZERO)


# Объёмная лапка с ягодными подушечками.
static func draw_pick_icon(c: CanvasItem, center: Vector2, r: float) -> void:
	c.draw_set_transform(center, -0.24, Vector2.ONE * r / 34.0)
	var toes := [Vector2(-23, -5), Vector2(-9, -19), Vector2(9, -19), Vector2(23, -5)]
	for layer in 3:
		var color: Color = [ResultScreen.OUTLINE, Color("dfbadc"), Color("fff7ed")][layer]
		var offset := Vector2.UP * (3 if layer == 2 else 0)
		var border := 4 if layer == 0 else 0
		c.draw_circle(Vector2(0, 9) + offset, 22 + border, color, true, -1, true)
		for toe: Vector2 in toes:
			c.draw_circle(toe + offset, 10 + border, color, true, -1, true)
	for toe: Vector2 in toes:
		draw_pad(c, toe + Vector2.UP * 2, 6)
	draw_pad(c, Vector2(0, 10), 12)
	c.draw_set_transform(Vector2.ZERO)


static func draw_pad(c: CanvasItem, at: Vector2, radius: float) -> void:
	c.draw_circle(at, radius, Color("bd3971"), true, -1, true)
	c.draw_circle(at + Vector2.UP, radius * 0.86, Color("ff73a7"), true, -1, true)
	c.draw_circle(at - Vector2.ONE * radius * 0.35, radius * 0.25, Color("ffd8eb"), true, -1, true)


static func draw_shuffle_icon(c: CanvasItem, center: Vector2, r: float) -> void:
	var head := PackedVector2Array([Vector2(7,-10), Vector2(29,-24), Vector2(30,0)])
	for half in 2:
		c.draw_set_transform(center, PI * half - 0.12, Vector2.ONE * r / 34.0)
		var color := Color.WHITE if half == 0 else Color("ffe15a")
		for layer in 2:
			var paint := ResultScreen.OUTLINE if layer == 0 else color
			c.draw_arc(Vector2.ZERO, 21, 3.42, 5.64, 24, paint, 19 if layer == 0 else 12, true)
			c.draw_circle(Vector2.from_angle(3.42) * 21, 9.5 if layer == 0 else 6, paint, true, -1, true)
			UI.smooth_polygon(c, head, paint, 8 if layer == 0 else 1.5)
		c.draw_arc(Vector2.ZERO, 25, 3.7, 4.93, 14, Color("fff8cf"), 2.5, true)
	c.draw_set_transform(Vector2.ZERO)


# Кнопки сохраняют ввод и анимацию. Неподвижные детали рисуем один раз
# в общую текстуру на видеокарте, без копирования изображения на процессор.
class ButtonArt extends SubViewport:
	const CELL := 120
	const COLS := 3
	var cells := {}
	var stamps: Array[CanvasItem] = []
	var ink := CanvasItemMaterial.new()
	var density := 0.0

	func _init() -> void:
		transparent_bg = true
		disable_3d = true
		gui_disable_input = true
		render_target_update_mode = UPDATE_DISABLED
		ink.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA

	func _ready() -> void:
		var parent_view := get_parent().get_viewport()
		parent_view.size_changed.connect(fit)
		fit()

	func fit() -> void:
		# Запас для пульсации лапки до 118 %. Цифры остаются живым текстом.
		var scale_x := get_parent().get_viewport().get_final_transform().get_scale().x
		var next := maxf(1.0, ceilf(scale_x * 1.2 * 4.0) / 4.0)
		if next == density:
			return
		density = next
		size = Vector2i(Vector2(COLS, ceilf(float(cells.size()) / COLS)) * CELL * density)
		canvas_transform = Transform2D.IDENTITY.scaled(Vector2.ONE * density)
		render_target_update_mode = UPDATE_ONCE
		for target in stamps:
			target.queue_redraw()

	func stamp(target: CanvasItem, center: Vector2, key: Variant, draw_art: Callable) -> void:
		if not cells.has(key):
			var corner := Vector2(cells.size() % COLS, floori(float(cells.size()) / COLS)) * CELL
			cells[key] = Rect2(corner, Vector2.ONE * CELL)
			var painter := Control.new()
			painter.position = cells[key].get_center()
			painter.draw.connect(func(): draw_art.call(painter))
			add_child(painter)
		target.material = ink
		target.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		stamps.append(target)
		target.draw.connect(paint.bind(target, center, cells[key]))

	func paint(target: CanvasItem, center: Vector2, tile: Rect2) -> void:
		target.draw_texture_rect_region(get_texture(), Rect2(center - tile.size * 0.5, tile.size),
				Rect2(tile.position * density, tile.size * density))
