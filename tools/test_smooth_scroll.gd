extends SceneTree

const List := preload("res://scripts/smooth_scroll.gd")
var list := List.new()
var taps := 0


func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func tap_at(pos: Vector2, down: bool, touch := false) -> void:
	if touch:
		var screen := InputEventScreenTouch.new()
		screen.position = pos
		screen.pressed = down
		root.push_input(screen, true)
	else:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = pos
		mouse.pressed = down
		root.push_input(mouse, true)


func drag_at(pos: Vector2, dy: float, touch: bool) -> void:
	if touch:
		var screen := InputEventScreenDrag.new()
		screen.position = pos
		screen.relative = Vector2(0, dy)
		root.push_input(screen, true)
	else:
		var mouse := InputEventMouseMotion.new()
		mouse.position = pos
		mouse.relative = Vector2(0, dy)
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(mouse, true)


func wheel(pos: Vector2, down: bool, amount := 1.0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	event.factor = amount
	event.position = pos
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func run() -> void:
	list.position = Vector2(50, 90)
	list.size = Vector2(420, 420)
	list.follow_focus = true
	root.add_child(list)
	var rows := VBoxContainer.new()
	list.add_child(rows)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in 12:
		var button := Button.new()
		button.custom_minimum_size = Vector2(270, 120)
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.pressed.connect(func(): taps += 1)
		rows.add_child(button)
	for frame in 8:
		await process_frame
	var pos := list.get_global_rect().get_center()
	wheel(pos, true)
	assert(list.scroll_vertical == 0)
	await process_frame
	assert(list.scroll_vertical > 0 and list.scroll_vertical < List.WHEEL_STEP)
	var halfway := list.scroll_vertical
	wheel(pos, false)
	await process_frame
	assert(list.scroll_vertical < halfway)
	for frame in 40:
		await process_frame
	assert(list.scroll_vertical == 0)
	wheel(pos, true, 0.25)
	wheel(list.get_v_scroll_bar().get_global_rect().get_center(), true, 0.5)
	assert(list.scroll_vertical == 0)
	for frame in 40:
		await process_frame
	assert(list.scroll_vertical == int(List.WHEEL_STEP * 0.75))
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0, 0.5)
	pan.position = pos
	root.push_input(pan, true)
	for frame in 16:
		await process_frame
	assert(list.scroll_vertical == int(List.WHEEL_STEP * 0.75 + List.PAN_STEP * 0.5))
	# Изменения позиции вне анимации должны иметь приоритет.
	wheel(pos, true)
	await process_frame
	list.scroll_vertical = 12
	for frame in 6:
		await process_frame
	assert(list.scroll_vertical == 12)
	list.scroll_vertical = 0
	await process_frame
	for touch in [false, true]:
		var start := Vector2(150, 475)
		tap_at(start, true, touch)
		assert(list.scroll_vertical == 0)
		drag_at(start + Vector2.UP * 4, -4, touch)
		assert(list.scroll_vertical == 0)
		drag_at(start + Vector2.UP * 27, -23, touch)
		assert(list.scroll_vertical == 27 - list.scroll_deadzone)
		tap_at(start + Vector2.UP * 27, false, touch)
		var released := list.scroll_vertical
		await process_frame
		assert(list.scroll_vertical > released and taps == 0)
		# Первое касание тормозит инерцию, следующее активирует кнопку.
		tap_at(pos, true, touch)
		tap_at(pos, false, touch)
		assert(taps == 0)
		tap_at(pos, true, touch)
		tap_at(pos, false, touch)
		assert(taps == 1)
		taps = 0
		list.scroll_vertical = 0
		await process_frame
	# Всплывающее окно поверх списка перехватывает ввод.
	var overlay := ColorRect.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	wheel(pos, true)
	for frame in 6:
		await process_frame
	assert(list.scroll_vertical == 0)
	overlay.queue_free()
	await process_frame
	# В магазине поверх раунда игра стоит на паузе, витрина остаётся активной.
	list.process_mode = Node.PROCESS_MODE_ALWAYS
	paused = true
	wheel(pos, true)
	for frame in 6:
		await process_frame
	assert(list.scroll_vertical > 0)
	paused = false
	var key := InputEventKey.new()
	key.keycode = KEY_DOWN
	key.pressed = true
	root.push_input(key, true)
	assert(list.follow_focus)
	rows.get_child(-1).grab_focus()
	for frame in 3:
		await process_frame
	assert(list.get_global_rect().encloses(rows.get_child(-1).get_global_rect()))
	list.queue_free()
	await process_frame
	print("PASS колесо, тачпад, мышь, касание, фокус, остановка, нажатие, перекрытие окна")
	quit()
