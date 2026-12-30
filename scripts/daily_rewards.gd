extends ColorRect

signal claimed(gift: Dictionary)

const Finish := preload("res://scripts/shop_finish.gd")
const Art := preload("res://scripts/shop_art.gd")
const NAMES := {"slot": "место на ленте", "pick": "выбор панды", "shuffle": "перемешивание",
	"coins": "монеты", "lives": "жизни", "speed": "скорость ×2, минут"}

var progress: ProgressBar
var caption: Label
var headings: Array[Label] = []
var tiles: Array[Button] = []
var displayed_date := 0


func _ready() -> void:
	name = "DailyRewards"
	color = UI.POPUP_DIM
	z_index = 3
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var card := Panel.new()
	card.size = Vector2(656, 1064)
	card.set_anchors_and_offsets_preset(PRESET_CENTER, PRESET_MODE_KEEP_SIZE)
	Finish.window(card)
	add_child(card)
	var title := UI.label("Ежедневные награды", 42)
	Finish.heading(title, false)
	title.position = Vector2(20, 15)
	title.size = Vector2(550, 82)
	card.add_child(title)
	var dismiss := UI.close_button(hide, 66)
	dismiss.position = Vector2(560, 24)
	card.add_child(dismiss)

	var frame := Panel.new()
	frame.position = Vector2(32, 104)
	frame.size = Vector2(592, 260)
	frame.add_theme_stylebox_override("panel", UI.surface(Finish.EDGE, 25))
	frame.clip_children = CLIP_CHILDREN_ONLY
	card.add_child(frame)
	var artwork := TextureRect.new()
	var banner := UI.read_webp("res://assets/daily_rewards_banner.webp")
	if banner:
		artwork.texture = ImageTexture.create_from_image(banner)
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.mouse_filter = MOUSE_FILTER_IGNORE
	artwork.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	frame.add_child(artwork)

	caption = UI.label("", 26)
	Finish.typeface(caption, UI.INSET, 5)
	caption.position = Vector2(20, 370)
	caption.size = Vector2(616, 42)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(caption)
	progress = ProgressBar.new()
	progress.name = "RewardProgress"
	progress.accessibility_name = "Прогресс ежедневных наград"
	progress.position = Vector2(36, 420)
	progress.max_value = Progress.DAILY_REWARDS.size()
	progress.show_percentage = false
	progress.add_theme_font_size_override("font_size", 8)
	progress.size = Vector2(584, 16)
	progress.add_theme_stylebox_override("background", UI.surface(UI.INSET, 8))
	progress.add_theme_stylebox_override("fill", UI.surface(Color("ffdf44"), 8))
	card.add_child(progress)

	for i in Progress.DAILY_REWARDS.size():
		var tile := make_day_card(i)
		tile.position = Vector2(32 + 200 * (i % 3), 452 + 201 * (i / 3))
		card.add_child(tile)
		tiles.append(tile)
	var clock := Timer.new()
	clock.wait_time = 1.0
	clock.autostart = true
	clock.timeout.connect(func():
		if is_visible_in_tree() and displayed_date != Progress.daily_date():
			refresh())
	add_child(clock)
	refresh()


func make_day_card(i: int) -> Button:
	var gift: Dictionary = Progress.DAILY_REWARDS[i]
	var tile := Button.new()
	tile.name = "Day%d" % (i + 1)
	tile.size = Vector2(592, 164) if i == 6 else Vector2(192, 193)
	tile.pivot_offset = tile.size * 0.5
	tile.accessibility_name = "День %d" % (i + 1)
	for state in ["normal", "hover", "pressed", "disabled"]:
		tile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tile.add_theme_stylebox_override("focus", UI.focus_ring())
	tile.draw.connect(draw_tile.bind(tile, i))
	tile.pressed.connect(collect.bind(i + 1))
	var heading := UI.label("", 25)
	Finish.typeface(heading, Finish.EDGE, 5)
	heading.size = Vector2(tile.size.x, 44)
	heading.position.y = 5
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(heading)
	headings.append(heading)
	var index := 0
	for kind in gift:
		var count: int = gift[kind]
		tile.accessibility_name += ", %s — %d" % [NAMES[kind], count]
		var at := Vector2(tile.size.x / 2, 94)
		var diameter := 82
		if i == 5:
			at.x += -43 if index == 0 else 43
			diameter = 68
		elif i == 6:
			at.x += -172 if index == 0 else 73
			diameter = 88
			at.y = 96
		add_icon(tile, kind, at, diameter, i)
		var value := "×%d" % count
		if kind == "coins":
			value = "1 000" if count == 1000 else str(count)
		elif kind == "speed":
			value = "%d мин" % count
		var amount := UI.label(value, 38 if i == 6 else 30)
		Finish.typeface(amount, Finish.EDGE, 6)
		amount.mouse_filter = MOUSE_FILTER_IGNORE
		amount.size = Vector2(84 if i == 5 else 134, 42)
		amount.position = at + (Vector2(42, -25) if i == 6 else Vector2(-amount.size.x / 2, 33))
		amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile.add_child(amount)
		index += 1
	return tile


func add_icon(tile: Button, kind: String, at: Vector2, width: int, i: int) -> void:
	var icon: Control
	if kind in ["coins", "lives"]:
		icon = Art.make(kind, {4: 1, 6: 2}.get(i, 0) if kind == "coins" else 0)
		icon.custom_minimum_size = Vector2.ZERO
	else:
		icon = Control.new()
		var center := Vector2.ONE * width * 0.5
		icon.draw.connect(func():
			if kind == "speed":
				UI.draw_centered_icon(icon, UI.SPEED_ICON, center, width)
			else:
				BoosterBar.draw_icon(kind, icon, center, width * 0.48))
	if kind == "speed":
		var badge := UI.label("×2", 22)
		badge.mouse_filter = MOUSE_FILTER_IGNORE
		Finish.typeface(badge, Finish.EDGE, 5)
		badge.position = Vector2(54, 41)
		icon.add_child(badge)
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.size = Vector2.ONE * width
	icon.position = at - icon.size * 0.5
	tile.add_child(icon)


func draw_tile(tile: Button, i: int) -> void:
	var base := Finish.GOLD if i == 6 else Color("35abff")
	if not tile.disabled:
		base = Color("18d966")
	elif i < progress.value:
		base = Color("366bb9")
	Finish.candy(tile, tile, base, 24)
	var well := Rect2(11, 48, tile.size.x - 22, tile.size.y - 68)
	var inner := Color("fff3c7") if i == 6 else Color("dbf4ff")
	if not tile.disabled:
		inner = Color("dbffde")
	Finish.slab(tile, well, 15, base.darkened(0.55))
	Finish.gradient(tile, well.grow(-3), 12, Color.WHITE, inner)
	if i == 6:
		for side in [-1, 1]:
			Finish.sparkle(tile, Vector2(tile.size.x / 2 + side * 111, 26), 10, Color("fffda5"))


func refresh() -> void:
	var status := Progress.daily_status(Progress.load_config())
	displayed_date = status.today
	progress.value = status.collected
	caption.text = "Нажми на подарок дня" if status.available else "Следующий подарок завтра"
	for i in tiles.size():
		var taken: bool = i < status.collected
		var active: bool = status.available and i == status.collected
		tiles[i].disabled = not active
		tiles[i].modulate = Color("8ba3cf") if taken else Color.WHITE
		headings[i].text = "Получено" if taken else "Сегодня" if active else "День %d" % (i + 1)
		tiles[i].queue_redraw()


func collect(day: int) -> void:
	var gift := Progress.claim_daily(day)
	refresh()
	if gift.is_empty():
		return
	UI.play_click(self)
	claimed.emit(gift)
	if gift.has("speed"):
		match Progress.speed_access():
			Progress.SpeedAccess.LOCKED:
				caption.text = "30 минут сохранены до уровня %d" % Progress.SPEED_FROM
			Progress.SpeedAccess.READY:
				caption.text = "К пробе ×2 добавлено 30 минут"
			Progress.SpeedAccess.TRIAL:
				caption.text = "Добавлено 30 минут ускорения"
			Progress.SpeedAccess.OWNED:
				caption.text = "Скорость ×2 уже открыта навсегда"
	celebrate(tiles[day - 1])


# Короткий всплеск вокруг выбранного подарка. Следующие нажатия не блокируются.
func celebrate(tile: Button) -> void:
	var flash := Node2D.new()
	flash.position = tile.size * 0.5
	tile.add_child(flash)
	flash.draw.connect(func():
		for i in 12:
			var dir := Vector2.from_angle(i * TAU / 12)
			var radius := Vector2(minf(160, tile.size.x * 0.56), 92)
			Finish.sparkle(flash, dir * radius, 10 if i % 2 else 16, Color.WHITE if i % 2 else Color("ffda40")))
	var t := tile.create_tween()
	tile.scale = Vector2.ONE * 0.93
	flash.scale = Vector2.ONE * 0.28
	t.tween_property(tile, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(flash, "scale", Vector2.ONE * 1.35, 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(flash, "modulate:a", 0.0, 0.26).set_delay(0.18)
	t.tween_callback(flash.queue_free)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		accept_event()
		hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()
