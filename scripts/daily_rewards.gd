extends ColorRect

signal claimed(amount: int)

var fireworks: Fireworks
var progress: ProgressBar
var claim: Button
var headings: Array[Label] = []
var tiles: Array[Panel] = []
var displayed_date := 0


func _ready() -> void:
	name = "DailyRewards"
	color = UI.POPUP_DIM
	z_index = 3
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var card := Panel.new()
	card.set_anchors_and_offsets_preset(PRESET_CENTER)
	card.offset_left = -280
	card.offset_right = 280
	card.offset_top = -464
	card.offset_bottom = 464
	card.add_theme_stylebox_override("panel", UI.surface(UI.CARD, 38))
	add_child(card)

	var art_frame := Panel.new()
	art_frame.position = Vector2(28, 84)
	art_frame.size = Vector2(504, 284)
	var art_border := StyleBoxFlat.new()
	art_border.bg_color = UI.INSET
	art_border.set_corner_radius_all(23)
	art_frame.add_theme_stylebox_override("panel", art_border)
	card.add_child(art_frame)

	var art_clip := Panel.new()
	art_clip.position = Vector2(4, 4)
	art_clip.size = art_frame.size - Vector2(8, 8)
	var mask := StyleBoxFlat.new()
	mask.set_corner_radius_all(19)
	art_clip.add_theme_stylebox_override("panel", mask)
	art_clip.clip_children = CLIP_CHILDREN_ONLY
	art_frame.add_child(art_clip)

	var artwork := TextureRect.new()
	artwork.texture = load("res://assets/daily_rewards_banner.webp")
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.mouse_filter = MOUSE_FILTER_IGNORE
	artwork.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	art_clip.add_child(artwork)

	var title := UI.label("Ежедневные награды", 37)
	title.position = Vector2(18, 12)
	title.size = Vector2(462, 64)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(title)
	var dismiss := UI.close_button(hide, 62)
	dismiss.position = Vector2(478, 12)
	card.add_child(dismiss)
	add_reward_calendar(card)


func add_reward_calendar(card: Panel) -> void:
	var calendar := VBoxContainer.new()
	calendar.name = "RewardCalendar"
	calendar.position = Vector2(32, 390)
	calendar.size.x = 496
	calendar.add_theme_constant_override("separation", 14)
	card.add_child(calendar)

	progress = ProgressBar.new()
	progress.name = "RewardProgress"
	progress.accessibility_name = "Прогресс ежедневных наград"
	progress.custom_minimum_size.y = 25
	progress.max_value = Progress.DAILY_COINS.size()
	progress.show_percentage = false
	progress.add_theme_stylebox_override("background", UI.surface(UI.INSET, 13))
	progress.add_theme_stylebox_override("fill", UI.surface(UI.ACCENT, 13))
	calendar.add_child(progress)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	calendar.add_child(grid)
	for day in range(1, 7):
		var tile := make_day_card(day, UI.ROW, 130)
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(tile)

	calendar.add_child(make_day_card(7, UI.ACCEPT, 118))
	claim = UI.popup_button("Забрать", UI.ACCEPT, collect, Vector2(470, 72), 31)
	claim.name = "ClaimReward"
	claim.size_flags_horizontal = SIZE_SHRINK_CENTER
	calendar.add_child(claim)
	var clock := Timer.new()
	clock.wait_time = 1.0
	clock.autostart = true
	clock.timeout.connect(func():
		if is_visible_in_tree() and displayed_date != Progress.daily_date():
			refresh())
	add_child(clock)


func refresh() -> void:
	var status := Progress.daily_status(Progress.load_config())
	displayed_date = status.today
	progress.value = status.collected
	for i in tiles.size():
		var taken: bool = i < status.collected
		var active: bool = status.available and i == status.collected
		tiles[i].modulate = Color.WHITE if active else Color("939ec4") if taken else Color("d6dcf3")
		headings[i].text = "Получено" if taken else "Сегодня" if active else "День %d" % (i + 1)
	claim.disabled = not status.available
	claim.text = "Забрать" if status.available else "До завтра!"


func collect() -> void:
	var amount := Progress.claim_daily()
	refresh()
	if amount > 0:
		claimed.emit(amount)
		launch_fireworks()


func launch_fireworks() -> void:
	if is_instance_valid(fireworks):
		fireworks.queue_free()
	fireworks = Fireworks.make()
	fireworks.z_index = 1
	add_child(fireworks)


func make_day_card(day: int, color: Color, height: int) -> Panel:
	var tile := Panel.new()
	tile.custom_minimum_size = Vector2(0, height)
	var body := StyleBoxFlat.new()
	body.bg_color = UI.INSET
	body.border_color = UI.INSET
	body.set_border_width_all(3)
	body.border_width_bottom = 3
	body.set_corner_radius_all(18)
	tile.add_theme_stylebox_override("panel", body)

	var heading := PanelContainer.new()
	heading.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	heading.offset_left = 3
	heading.offset_right = -3
	heading.offset_top = 3
	var strip := StyleBoxFlat.new()
	strip.bg_color = color
	strip.border_color = body.border_color
	strip.border_width_bottom = 2
	strip.corner_radius_top_left = 15
	strip.corner_radius_top_right = 15
	strip.content_margin_top = 5
	strip.content_margin_bottom = 5
	heading.add_theme_stylebox_override("panel", strip)
	var caption := UI.label("День %d" % day, 25)
	heading.add_child(caption)
	tile.add_child(heading)
	headings.append(caption)
	tiles.append(tile)

	var reward := HBoxContainer.new()
	reward.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	reward.offset_top = 44
	reward.alignment = BoxContainer.ALIGNMENT_CENTER
	reward.add_theme_constant_override("separation", 6)
	var icon := CoinIcon.make(36)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	reward.add_child(icon)
	var amount := UI.label("+%d" % Progress.DAILY_COINS[day - 1], 29)
	reward.add_child(amount)
	tile.add_child(reward)
	return tile


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		accept_event()
		hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()
