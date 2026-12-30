extends ScrollContainer

# Расстояния в точках макета. Колесо перемещает примерно на одну строку настроек.
const WHEEL_STEP := 104.0
const PAN_STEP := 40.0
const WHEEL_RATE := 19.0
const PAN_RATE := 48.0
const FRICTION := 6.0
const MAX_SPEED := 3600.0
const NONE := -2
const MOUSE := -1

@onready var bar := get_v_scroll_bar()
var pointer := NONE
var last_y := 0.0
var last_time := 0
var dragging := false
var speed := 0.0
var target := 0.0
var rate := 0.0
var previous := 0.0


func _ready() -> void:
	scroll_deadzone = 9
	mouse_force_pass_scroll_events = false
	set_process(false)
	set_process_input(follow_focus)
	bar.gui_input.connect(_scroll_input)
	visibility_changed.connect(_cancel)


# При касании частично видимой кнопки автопереход к фокусу дёргает список.
# Сохраняем его для клавиатуры и геймпада.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		follow_focus = false
	elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		follow_focus = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_cancel()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_press(MOUSE, event.position.y, event.pressed, event.canceled)
	elif event is InputEventScreenTouch:
		_press(event.index, event.position.y, event.pressed, event.canceled)
	elif event is InputEventMouseMotion and pointer == MOUSE:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_move(event.position.y)
		else:
			_cancel()
	elif event is InputEventScreenDrag and event.index == pointer:
		_move(event.position.y)
	else:
		_scroll_input(event)
		return
	# Обрабатываем только события, дошедшие до списка. Штатный обработчик
	# ScrollContainer не должен применить к тому же жесту вторую инерцию.
	accept_event()


func _scroll_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		# Захват штатного ползунка прерывает инерцию.
		set_process(false)
		return
	if event is InputEventPanGesture:
		_nudge(event.delta.y * PAN_STEP, PAN_RATE)
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			var sign_y := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			var factor: float = event.factor if event.factor > 0 else 1.0
			_nudge(sign_y * WHEEL_STEP * factor, WHEEL_RATE)
	else:
		return
	accept_event()


func _nudge(amount: float, ease: float) -> void:
	if pointer != NONE or is_zero_approx(amount):
		return
	# При смене направления начинаем от текущей позиции, без очереди рывков.
	var base := bar.value
	if is_processing() and rate == ease and bar.value == previous and (target - base) * amount > 0:
		base = target
	_animate(clampf(base + amount, 0.0, bar.max_value - bar.page), ease)


func _press(id: int, y: float, down: bool, canceled: bool) -> void:
	if down:
		if pointer != NONE and pointer != id:
			# Второй палец не должен покупать товар. Дубликат от эмуляции мыши игнорируем.
			if pointer >= 0 and id >= 0:
				_begin_drag()
			return
		var braking := (is_processing() and rate == FRICTION and bar.value == previous
				and absf(target - bar.value) > scroll_deadzone)
		_cancel()
		pointer = id
		last_y = y
		last_time = Time.get_ticks_usec()
		if braking:
			_begin_drag()
	elif id == pointer:
		var coast := dragging and not canceled and Time.get_ticks_usec() - last_time < 80000
		var distance := speed / FRICTION
		_cancel()
		if coast:
			_animate(bar.value + distance, FRICTION)


func _begin_drag() -> void:
	# Отменяем ожидающее нажатие, даже если палец остался над той же ценой.
	propagate_notification(NOTIFICATION_SCROLL_BEGIN)
	if not dragging:
		dragging = true
		scroll_started.emit()


func _move(y: float) -> void:
	var dy := last_y - y
	if not dragging:
		if absf(dy) <= scroll_deadzone:
			return
		_begin_drag()
		dy -= signf(dy) * scroll_deadzone
	var now := Time.get_ticks_usec()
	var dt := maxf((now - last_time) * 0.000001, 1.0 / 240.0)
	var before := bar.value
	bar.value += dy
	var instant := clampf((bar.value - before) / dt, -MAX_SPEED, MAX_SPEED)
	speed = lerpf(speed, instant, 1.0 - exp(-dt * 32.0))
	last_y = y
	last_time = now


func _cancel() -> void:
	set_process(false)
	pointer = NONE
	speed = 0.0
	if dragging:
		dragging = false
		propagate_notification(NOTIFICATION_SCROLL_END)
		scroll_ended.emit()


func _animate(destination: float, ease: float) -> void:
	previous = bar.value
	target = destination
	rate = ease
	set_process(target != previous)


func _process(delta: float) -> void:
	# Если положение изменили ползунком, клавиатурой или из кода, не тянем назад.
	if bar.value != previous:
		set_process(false)
		return
	var next := lerpf(previous, target, 1.0 - exp(-rate * delta))
	if absf(next - target) < 0.5:
		next = target
	bar.value = next
	previous = bar.value
	if next == target or bar.value != next:
		set_process(false)
