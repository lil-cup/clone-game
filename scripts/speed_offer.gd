extends VBoxContainer

# Одна карточка для главного меню и для приостановленного раунда.
signal closed

const Access := Progress.SpeedAccess
const Preview := preload("res://scripts/speed_preview.gd")
var description := UI.label("", 29)
var primary: Button
var preview: Preview
var access: int
var trial_end := 0
var last_second := -1
var finished := false


func _ready() -> void:
	name = "SpeedOffer"
	add_theme_constant_override("separation", 14)
	add_child(description)
	preview = Preview.new()
	add_child(preview)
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
			description.text = "Панды поедут вдвое быстрее.\n30 минут с момента нажатия,\nдаже если закрыть игру."
			primary.text = "Попробовать бесплатно"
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
