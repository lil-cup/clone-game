class_name CardScreen
extends Control

# Общая карточка для бустеров и подтверждения выхода из уровня.
const WIDTH := 620.0

var price := 0
var title_text := ""
var caption_text := ""
var button_text := ""
var painter: Callable    # рисует картинку: painter.call(control), центр картинки — (0, 0)
var glow := Color.WHITE  # цвет лучей за картинкой
var sparkles := true
var on_ok: Callable
var on_cancel: Callable  # если задан — в шапке крестик

var content: Control
var stage: Control
var rays: Control
var icon: Node2D  # Node2D, а не Control: контролы стоят на целых пикселях, и покачивание дёргалось
var button: Button
var sparkle_wait := 0.3


# «Новый бустер»: подарок перед уровнем, где бустер открывается.
static func booster_gift(id: String, claimed: Callable) -> CardScreen:
	var screen := CardScreen.new()
	screen.title_text = "Новый бустер"
	screen.caption_text = BoosterBar.caption(id)
	screen.button_text = "Забрать %d" % Progress.BOOSTER_GIFT_AMOUNT
	screen.painter = func(c: CanvasItem): BoosterBar.draw_icon(id, c, Vector2.ZERO, 92.0)
	screen.on_ok = claimed
	screen.build()
	return screen


# Цена и описание одинаковы при любом балансе. Решение о покупке принимает BoosterBar.
static func buy_booster(id: String, confirm: Callable, cancelled: Callable) -> CardScreen:
	var screen := CardScreen.new()
	match id:
		"slot":
			screen.title_text = "+1 место на ленте"
			screen.caption_text = "До конца уровня на ленте будет\nна одно место больше."
		"pick":
			screen.title_text = "Выбрать любую панду"
			screen.caption_text = "Можно отправить на ленту панду\nиз любого ряда, даже из последнего."
		"shuffle":
			screen.title_text = "Перемешать панд"
			screen.caption_text = "Меняет панд местами в очереди.\nСвязки и панды под замком\nостаются на месте."
	screen.price = Progress.booster_price(id)
	screen.button_text = "%d @" % screen.price
	screen.on_ok = confirm
	screen.painter = func(c: CanvasItem): BoosterBar.draw_icon(id, c, Vector2.ZERO, 92.0)
	screen.on_cancel = cancelled
	screen.build()
	return screen


# «Вы уверены?»: выход из уровня стоит жизни.
static func lose_life(action: String, confirmed: Callable, cancelled: Callable) -> CardScreen:
	var screen := CardScreen.new()
	screen.title_text = "Вы уверены?"
	screen.caption_text = "Вы потеряете 1 жизнь"
	screen.button_text = action
	screen.painter = draw_broken_heart
	screen.glow = Color(1.0, 0.55, 0.65)
	screen.sparkles = false
	screen.on_ok = confirmed
	screen.on_cancel = cancelled
	screen.build()
	return screen


func build() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	process_mode = PROCESS_MODE_ALWAYS  # игра под ним стоит на паузе

	var dim := ColorRect.new()
	dim.color = UI.POPUP_DIM
	dim.set_anchors_preset(PRESET_FULL_RECT)
	add_child(dim)

	content = Control.new()
	content.set_anchors_preset(PRESET_CENTER)
	content.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(content)

	var card := PanelContainer.new()
	UI.Finish.window(card, 18)
	card.custom_minimum_size.x = WIDTH
	card.mouse_filter = MOUSE_FILTER_IGNORE
	content.add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	card.add_child(column)

	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UI.surface(Color.TRANSPARENT, 20, 12))
	var title := UI.label(title_text, 36 if price > 0 else 43)
	title.custom_minimum_size.y = 68
	if on_cancel.is_valid():
		header.get_theme_stylebox("panel").content_margin_right = 76
	UI.Finish.heading(title, not on_cancel.is_valid())
	header.add_child(title)
	column.add_child(header)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var margin := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	margin.add_child(body)
	column.add_child(margin)

	stage = Control.new()
	stage.custom_minimum_size.y = 272
	stage.draw.connect(UI.Finish.well.bind(stage))
	stage.clip_contents = true
	stage.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_child(stage)
	rays = Control.new()
	rays.draw.connect(func(): draw_rays(rays))
	stage.add_child(rays)
	icon = Node2D.new()
	icon.draw.connect(func(): painter.call(icon))
	stage.add_child(icon)
	stage.resized.connect(func():
		rays.position = stage.size / 2.0
		icon.position = stage.size / 2.0)

	var caption := UI.label(caption_text, 28 if price > 0 else 36)
	UI.Finish.typeface(caption, UI.INSET, 4)
	body.add_child(caption)

	# Кнопка в обёртке: контейнер сбрасывает масштаб детям, а ей нужно выпрыгнуть.
	button = UI.popup_button(button_text, UI.ACCEPT if sparkles else UI.DANGER, ok, Vector2(448, 96), 40)
	if price > 0:
		UI.put_price(button, button_text)
		button.accessibility_name = "Купить за %d монет" % price
	var holder := Control.new()
	holder.custom_minimum_size = button.get_combined_minimum_size()
	holder.size_flags_horizontal = SIZE_SHRINK_CENTER
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(button)
	body.add_child(holder)

	var close: Button
	if on_cancel.is_valid():
		close = UI.close_button(cancel, 72)
		close.focus_mode = FOCUS_NONE
		content.add_child(close)

	# После раскладки текста высота карточки может измениться.
	var align := func():
		card.position = -card.size / 2.0
		if close:
			close.position = card.position + Vector2(card.size.x - 72 - 24, 23)
	card.resized.connect(align)
	card.reset_size()
	align.call()


func _unhandled_input(event: InputEvent) -> void:
	if price > 0 and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()


func ok() -> void:
	close_with(on_ok)


func cancel() -> void:
	close_with(on_cancel)


func close_with(action: Callable) -> void:
	if button.disabled:
		return
	button.disabled = true
	mouse_filter = MOUSE_FILTER_IGNORE
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.2)
	t.tween_callback(func():
		if action.is_valid():
			action.call()
		queue_free())


# ---------- Анимация ----------

func _ready() -> void:
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)
	content.scale = Vector2.ONE * 1.12
	create_tween().tween_property(content, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	icon.scale = Vector2.ZERO
	button.scale = Vector2.ZERO
	await get_tree().process_frame
	button.pivot_offset = button.size / 2.0
	var t := create_tween()
	t.tween_interval(0.2)
	t.tween_property(icon, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(button, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Картинка плавно покачивается вверх-вниз.
	t.tween_callback(func():
		var bob := icon.create_tween().set_loops()
		bob.tween_property(icon, "position:y", icon.position.y - 8, 0.8).set_trans(Tween.TRANS_SINE)
		bob.tween_property(icon, "position:y", icon.position.y, 0.8).set_trans(Tween.TRANS_SINE))


func _process(delta: float) -> void:
	rays.rotation += delta * 0.3
	if not sparkles:
		return
	sparkle_wait -= delta
	if sparkle_wait <= 0.0:
		sparkle_wait = randf_range(0.2, 0.45)
		var spot := Vector2.from_angle(randf() * TAU) * randf_range(100, 140)
		Sparkle.spawn(stage, stage.size / 2.0 + spot, randf_range(10, 18))


func draw_rays(c: Control) -> void:
	var clear := Color(glow, 0.0)
	for i in 14:
		var angle := TAU * i / 14
		var half := TAU / 14 * 0.22
		var points := PackedVector2Array([Vector2.ZERO, Vector2.from_angle(angle - half) * 300.0, Vector2.from_angle(angle + half) * 300.0])
		c.draw_polygon(points, PackedColorArray([Color(glow, 0.21), clear, clear]))
	for k in 5:
		c.draw_circle(Vector2.ZERO, 32.0 * (5 - k), Color(glow, 0.04))


# Сердце с трещиной сверху вниз и «-1» сбоку.
static func draw_broken_heart(c: CanvasItem) -> void:
	UI.draw_heart(c, Vector2.ZERO, 210.0, true)

	var font: Font = UI.number_font()
	var at := Vector2(52, 62)
	c.draw_string_outline(font, at, "-1", HORIZONTAL_ALIGNMENT_LEFT, -1, 84, 22, ResultScreen.OUTLINE)
	c.draw_string(font, at, "-1", HORIZONTAL_ALIGNMENT_LEFT, -1, 84, Color.WHITE)
