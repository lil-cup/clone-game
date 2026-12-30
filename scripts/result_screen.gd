class_name ResultScreen
extends Control

# У панды и награды разные анимации. Панда выглядывает из-за ленты.
const Art := preload("res://scripts/shop_art.gd")
const Finish := preload("res://scripts/shop_finish.gd")
const OUTLINE := Color("10224d")
const GLOW := Color(1.0, 0.93, 0.55)
const HEART := Color("ff2f69")
const HEART_DARK := Color("781243")
const RIBBON_Y := -140.0
const BADGE_Y := -305.0

const PRIZE_HEADING := "Награда"
const CLAIM := "Забрать"
const RETRY := "Заново"
const OVERFLOW := "Запас заполнен"
const TIMEOUT := "Время вышло"
const OVERFLOW_HINT := "Панде не хватило места.\nОтправляй панд из запаса\nдо возвращения следующей."

var won := false
var dim: ColorRect
var content: Control
var rays: Control      # только у победы
var badge: TextureRect
var stage: Control
var stage_rays: Control
var prize: Control     # монета или сердце
var amount: Label
var gem_reward: HBoxContainer
var button: Button
var heart_halves: Array[Control] = []
var sparkle_wait := 0.6

# На плотных экранах браузер растеризует жирный шрифт и обводку при первом
# показе. Прогреваем именно стиль и строку окна по одному символу за кадр.
# Пустой или скрытый Label не заполняет кеш глифов.
class TextWarmup extends Label:
	var pending: Array = []
	var line := ""
	var cursor := 0

	func _init(number: int, timed: bool) -> void:
		position = Vector2(-4096, -4096)
		mouse_filter = MOUSE_FILTER_IGNORE
		horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# Текст, кегль, толщина обводки, оформление магазина.
		pending = [
			[ResultScreen.level_title(number, true), 45, 7, true],
			[ResultScreen.level_title(number, false), 41, 7, true],
			[OVERFLOW.to_upper(), 40, 10, false],
			[CLAIM, 40, 6, true],
			[RETRY, 40, 6, true],
			[PRIZE_HEADING, 38, 8, true],
			[ResultScreen.win_subtitle(number), 31, 5, true],
			[str(Progress.LEVEL_REWARD), 64, 14, false],
			[OVERFLOW_HINT, 25, 0, false],
		]
		if timed:
			pending.push_front([TIMEOUT.to_upper(), 40, 10, false])

	func _process(_delta: float) -> void:
		if cursor == line.length():
			if pending.is_empty():
				queue_free()
				return
			var row: Array = pending.pop_front()
			var outline: int = row[2]
			add_theme_font_size_override("font_size", row[1])
			if row[3]:
				UI.Finish.typeface(self, Color.BLACK, outline)
			else:
				add_theme_font_override("font", preload("res://fonts/nunito_ui.tres"))
				add_theme_constant_override("outline_size", outline)
			line = row[0]
			cursor = 0
		cursor += 1
		text = line.left(cursor)


static func level_title(number: int, victory: bool) -> String:
	return "Все уровни" if victory and number >= Level.count() else "Уровень %d" % number


static func win_subtitle(number: int) -> String:
	return "пройдены!" if number >= Level.count() else "пройден!"


static func win(title: String, subtitle: String, reward: int, gems: int, on_claim: Callable) -> ResultScreen:
	var screen := ResultScreen.new()
	screen.won = true
	screen.build(title, subtitle)
	screen.rays = screen.canvas(Vector2(0, BADGE_Y - 10), func(c): screen.draw_rays(c, 16, 300.0, GLOW))
	screen.add_mascot(Art.Panda.WIN, BADGE_Y)
	var box := screen.add_card(PRIZE_HEADING)
	var coin := CoinIcon.make(140)
	screen.amount = screen.outlined(str(reward), 64, 14)
	screen.add_stage(box, coin, Color(0.75, 0.9, 1.0))
	screen.amount.scale = Vector2.ZERO
	screen.stage.add_child(screen.amount)
	if gems > 0:
		screen.gem_reward = UI.crystal_amount(gems, 64, 106)
		screen.stage.add_child(screen.gem_reward)
		screen.gem_reward.reset_size()
		screen.gem_reward.scale = Vector2.ZERO
	screen.add_button(box, CLAIM, UI.GREEN, on_claim)
	screen.add_ribbon()
	return screen


static func fail(title: String, on_retry: Callable, on_close: Callable, reason := "Не получилось") -> ResultScreen:
	var screen := ResultScreen.new()
	screen.build(title, "")
	screen.add_mascot(Art.Panda.FAIL, BADGE_Y + 64)
	var box := screen.add_card("")
	var heart := Control.new()
	heart.custom_minimum_size = Vector2(150, 140)
	heart.size = heart.custom_minimum_size
	heart.pivot_offset = heart.size / 2.0
	screen.build_heart(heart)
	screen.add_stage(box, heart, Color(1.0, 0.75, 0.85))
	box.add_child(screen.make_divider(reason))
	if reason == OVERFLOW:
		box.add_child(UI.label(OVERFLOW_HINT, 25))
	screen.add_button(box, RETRY, UI.GREEN, on_retry)
	screen.add_ribbon()
	screen.add_close(on_close)
	return screen


# ---------- Сборка ----------

var title_text := ""
var subtitle_text := ""
var card: PanelContainer


func build(title: String, subtitle: String) -> void:
	title_text = title
	subtitle_text = subtitle
	set_anchors_preset(PRESET_FULL_RECT)
	process_mode = PROCESS_MODE_ALWAYS

	dim = ColorRect.new()
	dim.color = UI.POPUP_DIM
	dim.set_anchors_preset(PRESET_FULL_RECT)
	add_child(dim)

	content = Control.new()
	content.set_anchors_preset(PRESET_CENTER)
	content.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(content)


func add_mascot(face: Art.Panda, y: float) -> void:
	badge = Art.mascot(face, Vector2(264, 264))
	badge.position = Vector2(0, y) - badge.pivot_offset
	content.add_child(badge)


func canvas(pos: Vector2, painter: Callable) -> Control:
	var c := Control.new()
	c.position = pos
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.draw.connect(func(): painter.call(c))
	content.add_child(c)
	return c


func add_card(heading: String) -> VBoxContainer:
	card = PanelContainer.new()
	var style := Finish.window(card)
	style.content_margin_top = 96 if won else 120
	style.content_margin_bottom = 36
	style.content_margin_left = 34
	style.content_margin_right = 34
	card.custom_minimum_size.x = 540
	card.position = Vector2(-270, RIBBON_Y)
	card.mouse_filter = MOUSE_FILTER_IGNORE
	content.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	card.add_child(box)
	if heading != "":
		var label := UI.label(heading, 38)
		Finish.heading(label)
		box.add_child(label)
	return box


# Тёмная рамка с лучами и главным предметом посередине: монетой или сердцем.
func add_stage(box: VBoxContainer, item: Control, ray_color: Color) -> void:
	var frame := PanelContainer.new()
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color.TRANSPARENT
	frame.draw.connect(Finish.well.bind(frame))
	frame_style.set_corner_radius_all(28)
	frame.add_theme_stylebox_override("panel", frame_style)
	box.add_child(frame)

	stage = Control.new()
	stage.custom_minimum_size.y = 220
	stage.clip_contents = true
	stage.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_child(stage)
	stage_rays = Control.new()
	stage_rays.draw.connect(func(): draw_rays(stage_rays, 14, 260.0, ray_color))
	stage.add_child(stage_rays)
	prize = item
	prize.scale = Vector2.ZERO  # выпрыгнет позже
	stage.add_child(prize)
	stage.resized.connect(place_prize)


func place_prize() -> void:
	var center := stage.size / 2.0
	stage_rays.position = center
	if gem_reward:
		gem_reward.position = center + Vector2(108, 0) - gem_reward.size / 2.0
		center.x -= 108
	prize.position = center - prize.size / 2.0
	if amount:
		amount.position = center + Vector2(4, 8)


# Надпись между двумя тонкими линиями с ромбиками на концах.
func make_divider(text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	for side in 2:
		var line := Control.new()
		line.custom_minimum_size = Vector2(0, 20)
		line.size_flags_horizontal = SIZE_EXPAND_FILL
		line.draw.connect(func():
			var y := line.size.y / 2.0
			var tip := line.size.x if side == 0 else 0.0
			line.draw_line(Vector2(0, y), Vector2(line.size.x, y), OUTLINE, 4)
			UI.smooth_polygon(line, PackedVector2Array([
				Vector2(tip, y - 8), Vector2(tip + 8, y), Vector2(tip, y + 8), Vector2(tip - 8, y)]), OUTLINE, 1.5))
		row.add_child(line)
		if side == 0:
			row.add_child(outlined(text, 40, 10))
	return row


# Контейнер сбрасывает масштаб своим детям, поэтому кнопка лежит в простой обёртке,
# иначе она не сможет выпрыгнуть.
func add_button(box: VBoxContainer, text: String, color: Color, action: Callable) -> void:
	button = UI.popup_button(text, color, action, Vector2(395, 92), 40)
	button.scale = Vector2.ZERO
	var holder := Control.new()
	holder.custom_minimum_size = button.get_combined_minimum_size()
	holder.size_flags_horizontal = SIZE_SHRINK_CENTER
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(button)
	box.add_child(holder)


func add_ribbon() -> void:
	var ribbon := canvas(Vector2(0, RIBBON_Y), draw_ribbon if won else draw_header)
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", -8)
	text.position = Vector2(-250, -62) if won else Vector2(-250, 0)
	text.size = Vector2(500, 112 if won else 96)
	text.mouse_filter = MOUSE_FILTER_IGNORE
	var title := UI.label(title_text, 45 if won else 41)
	Finish.typeface(title, Color("71330d") if won else Finish.EDGE, 7)
	text.add_child(title)
	if subtitle_text != "":
		var subtitle := UI.label(subtitle_text, 31)
		Finish.typeface(subtitle, Color("71330d"), 5)
		text.add_child(subtitle)
	ribbon.add_child(text)


# Закрытие справа в шапке карточки.
func add_close(action: Callable) -> void:
	var close := UI.close_button(action, 76)
	close.position = Vector2(270 - 76 - 16, RIBBON_Y + 8)
	close.focus_mode = FOCUS_NONE
	content.add_child(close)


func outlined(text: String, font_size: int, outline: int) -> Label:
	var l := UI.label(text, font_size)
	l.uppercase = true
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", outline)
	return l


# ---------- Анимация ----------

func _ready() -> void:
	# Пока контейнеры укладывают текст, карточка уже непрозрачна.
	# Все части появляются за один короткий переход, как в меню паузы.
	content.scale = Vector2.ONE * 0.93
	dim.modulate.a = 0.5
	var rest := badge.position.y
	badge.position.y += 46
	badge.scale = Vector2.ONE * 0.85
	var entrance := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	entrance.tween_property(dim, "modulate:a", 1.0, 0.16)
	entrance.tween_property(content, "scale", Vector2.ONE, 0.18)
	entrance.tween_property(badge, "position:y", rest, 0.25)
	entrance.tween_property(badge, "scale", Vector2.ONE, 0.25)
	if won:
		entrance.tween_callback(flash).set_delay(0.15)

	await get_tree().process_frame
	place_prize()
	var reveal := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.tween_property(prize, "scale", Vector2.ONE, 0.22).set_delay(0.04).set_trans(Tween.TRANS_BACK)
	for label in [amount, gem_reward]:
		if label:
			label.pivot_offset = label.size / 2.0
			reveal.tween_property(label, "scale", Vector2.ONE, 0.17).set_delay(0.10)
	button.pivot_offset = button.size / 2.0
	reveal.tween_property(button, "scale", Vector2.ONE, 0.16).set_delay(0.12)
	if not won:
		for half in heart_halves:
			var side := 1.0 if half == heart_halves[0] else -1.0
			reveal.tween_property(half, "position", half.position + Vector2(7 * side, 2), 0.16).set_delay(0.19)
			reveal.tween_property(half, "rotation", 0.1 * side, 0.16).set_delay(0.19)


func flash() -> void:
	for side in [-1, 1]:
		for i in 3:
			var pos := Vector2(side * randf_range(145, 240), BADGE_Y + randf_range(-100, 92))
			Sparkle.spawn(content, pos, randf_range(10, 22))


func _process(delta: float) -> void:
	stage_rays.rotation -= delta * 0.25
	if not won:
		return
	rays.rotation += delta * 0.35
	# Время от времени на монете и у кубка вспыхивают искорки.
	sparkle_wait -= delta
	if sparkle_wait <= 0.0:
		sparkle_wait = randf_range(0.25, 0.5)
		if randf() < 0.6:
			Sparkle.spawn(stage, stage.size / 2.0 + Vector2(randf_range(-55, 55), randf_range(-55, 55)), randf_range(10, 18))
		else:
			Sparkle.spawn(content, Vector2(randf_range(-110, 110), BADGE_Y + randf_range(-90, 30)), randf_range(10, 18))


# ---------- Рисование ----------

# Каждый веер рисуется целиком. Между уровнями храним только две геометрии без цвета.
static var fans := {}


func draw_rays(c: Control, count: int, radius: float, color: Color) -> void:
	if not fans.has(count):
		var vertices := PackedVector2Array()
		var colors := PackedColorArray()
		var half := TAU / count * 0.22
		for i in count:
			var angle := TAU * i / count
			vertices.append(Vector2.ZERO)
			vertices.append(Vector2.from_angle(angle - half))
			vertices.append(Vector2.from_angle(angle + half))
			colors.append(Color(Color.WHITE, 0.55))
			colors.append(Color(Color.WHITE, 0.0))
			colors.append(Color(Color.WHITE, 0.0))
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_COLOR] = colors
		var fan := ArrayMesh.new()
		fan.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		fans[count] = fan
	c.draw_mesh(fans[count], null, Transform2D.IDENTITY.scaled(Vector2.ONE * radius), color)
	for k in 5:
		c.draw_circle(Vector2.ZERO, radius * 0.12 * (5 - k), Color(color, 0.07), true, -1.0, true)


# Строим контуры один раз. При расколе движутся уже нарисованные половины.
func build_heart(c: Control) -> void:
	var k := 4.2
	var right := PackedVector2Array()
	var left := PackedVector2Array()
	for i in 25:
		var t := PI * i / 24
		right.append(heart_point(t) * k)
		left.append(heart_point(PI + t) * k)
	# Трещина от нижнего кончика к ямке сверху. Концы трещины уже есть в контуре половинок,
	# поэтому берём только изломы между ними. Изломы начинаются повыше: у острого кончика
	# сердце узкое, и излом вылез бы за край.
	var top := heart_point(0) * k
	var tip := heart_point(PI) * k
	var zigzag := PackedVector2Array()
	for bend in [[0.3, 5.0], [0.5, -5.0], [0.7, 5.0], [0.85, -4.0]]:
		zigzag.append(tip.lerp(top, bend[0]) + Vector2(bend[1], 0))
	var right_half := right.duplicate()
	right_half.append_array(zigzag)
	var back := zigzag.duplicate()
	back.reverse()
	var left_half := left.duplicate()
	left_half.append_array(back)
	for points in [right_half, left_half]:
		var half := Control.new()
		half.position = c.size / 2.0
		half.mouse_filter = MOUSE_FILTER_IGNORE
		half.draw.connect(draw_half.bind(half, without_crowding(points), points == left_half))
		c.add_child(half)
		heart_halves.append(half)


func draw_half(half: Control, shape: PackedVector2Array, highlight: bool) -> void:
	var outline := shape.duplicate()
	outline.append(shape[0])
	UI.smooth_polygon(half, shape, HEART, 1.5)
	half.draw_polyline(outline, HEART_DARK, 5, true)
	if highlight:
		half.draw_set_transform(Vector2(-30, -30), -0.6, Vector2(14, 8))
		half.draw_circle(Vector2.ZERO, 1.0, Color(1, 1, 1, 0.75))


# Убирает точки, стоящие почти вплотную к предыдущей: на таких заливка не может
# разбить контур на треугольники (у ямки и кончика сердца кривая их даёт).
func without_crowding(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		if out.is_empty() or p.distance_to(out[-1]) > 2.0:
			out.append(p)
	if out.size() > 1 and out[0].distance_to(out[-1]) <= 2.0:
		out.remove_at(out.size() - 1)
	return out


# Классическая кривая сердца, ямка сверху при t = 0, кончик снизу при t = PI.
static func heart_point(t: float) -> Vector2:
	var x := 16.0 * pow(sin(t), 3)
	var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
	return Vector2(x, -y + 2.0)


# Лента с загнутыми хвостами по бокам.
func draw_ribbon(c: Control) -> void:
	for side in [-1.0, 1.0]:
		var tail := PackedVector2Array([
			Vector2(side * 220, -22), Vector2(side * 296, -22), Vector2(side * 270, 14),
			Vector2(side * 296, 50), Vector2(side * 220, 50)])
		UI.smooth_polygon(c, tail, Color("e77711"), 4.0)
		UI.smooth_polygon(c, PackedVector2Array([Vector2(side * 230, 48), Vector2(side * 250, 48), Vector2(side * 250, 66)]), OUTLINE, 1.5)
	draw_band(c, Rect2(-252, -64, 504, 122), Finish.GOLD)
	for side in [-1, 1]:
		Finish.sparkle(c, Vector2(205 * side, -6), 13, Color("fff7a4"))


func draw_header(c: Control) -> void:
	draw_band(c, Rect2(-270, -3, 540, 106), Finish.HEADING)


func draw_band(c: Control, rect: Rect2, tone: Color) -> void:
	Finish.slab(c, rect, 26, Finish.EDGE)
	Finish.slab(c, rect.grow(-4), 22, tone.darkened(0.39))
	rect.size.y -= 7
	Finish.gradient(c, rect.grow(-4), 22, tone.lightened(0.78), tone)
	Finish.gradient(c, rect.grow(-9), 17, tone.lightened(0.27), tone.darkened(0.08))
	Finish.rim(c, rect.grow(-8), 18, Color("ffffffa0"))
