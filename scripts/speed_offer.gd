extends VBoxContainer

# Одна карточка для главного меню и для приостановленного раунда.
signal closed

const Art := preload("res://scripts/shop_art.gd")
const Access := Progress.SpeedAccess
const Preview := preload("res://scripts/speed_preview.gd")
var description := UI.label("", 26)
var primary: Button
var preview: Preview
var access: int
var trial_end := 0
var last_second := -1
var finished := false


func _ready() -> void:
	name = "SpeedOffer"
	add_theme_constant_override("separation", 14)
	var intro := HBoxContainer.new()
	intro.add_theme_constant_override("separation", 14)
	intro.mouse_filter = MOUSE_FILTER_IGNORE
	var panda := Art.mascot(Art.Panda.SPEED, Vector2(158, 146))
	panda.custom_minimum_size = panda.size
	intro.add_child(panda)
	description.size_flags_horizontal = SIZE_EXPAND_FILL
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.Finish.typeface(description, UI.INSET, 4)
	intro.add_child(description)
	add_child(intro)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UI.surface(Color.TRANSPARENT, 20, 7))
	frame.draw.connect(UI.Finish.well.bind(frame))
	var clip := PanelContainer.new()
	clip.add_theme_stylebox_override("panel", UI.surface(Color.WHITE, 18))
	clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	preview = Preview.new()
	clip.add_child(preview)
	frame.add_child(clip)
	add_child(frame)
	primary = UI.popup_button("", UI.ACCEPT, confirm, Vector2(510, 90), 33)
	primary.name = "Confirm"
	add_child(primary)
	var back := UI.popup_button("Назад", UI.INSET, close, Vector2(510, 86), 32)
	back.name = "Back"
	add_child(back)
	refresh()


func refresh() -> void:
	access = Progress.speed_access()
	set_process(access == Access.TRIAL)
	match access:
		Access.LOCKED:
			description.text = "Откроется на уровне %d" % Progress.SPEED_FROM
			primary.hide()
		Access.READY:
			description.text = "Панды едут вдвое быстрее.\n%d мин с момента включения, даже если закрыть игру." % Progress.speed_minutes()
			primary.text = "Попробовать бесплатно" if Progress.read("speed_minutes") == 0 else "Включить на %d мин" % Progress.speed_minutes()
		Access.TRIAL, Access.OWNED:
			description.text = "Ускорение открыто навсегда.\nНа уровнях с таймером оно отключено."
			preview.multiplier = 2 if Progress.speed_boost_enabled() else 1
			primary.text = "Скорость ×%d" % preview.multiplier
			if access == Access.TRIAL:
				trial_end = Progress.read("speed_trial_until")
				_process(0.0)
		Access.EXPIRED:
			description.text = "Пробное время закончилось.\nОткрой ускорение навсегда."
			primary.text = ""
			var price := UI.crystal_amount(Progress.SPEED_PRICE, 36, 44)
			price.get_child(1).size_flags_vertical = SIZE_SHRINK_CENTER
			var title := UI.label("Купить навсегда", 31)
			UI.Finish.typeface(title, Color("093739"), 5)
			title.size_flags_vertical = SIZE_SHRINK_CENTER
			price.add_child(title)
			price.move_child(title, 0)
			price.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			price.offset_bottom = -4
			primary.accessibility_name = "Купить навсегда за %d кристаллов" % Progress.SPEED_PRICE
			primary.add_child(price)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var seconds := trial_end - Progress.now()
	if seconds <= 0:
		refresh()
	elif seconds != last_second:
		last_second = seconds
		description.text = "Осталось %s\nНа уровнях с таймером ×2 отключён." % UI.timer_text(seconds)


func confirm() -> void:
	if finished:
		return
	if access != Progress.speed_access():
		refresh()
		return
	match access:
		Access.READY:
			if Progress.start_speed_trial():
				close()
		Access.TRIAL, Access.OWNED:
			preview.multiplier = 3 - preview.multiplier
			Progress.set_speed_boost_enabled(preview.multiplier == 2)
			primary.text = "Скорость ×%d" % preview.multiplier
		Access.EXPIRED:
			if Progress.buy_speed_boost():
				close()
			else:
				description.text = "Не хватает кристаллов.\nСейчас у тебя %d из %d." % [Progress.crystals(), Progress.SPEED_PRICE]


func close() -> void:
	if finished:
		return
	finished = true
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
