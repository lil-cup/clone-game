extends Control

const Soundtrack := preload("res://scripts/soundtrack.gd")
const Art := preload("res://scripts/shop_art.gd")
const AWNING_HEIGHT := 196.0
const CANOPY_COLORS := [Color("6264df"), Color("54b8f1")]
const COINS := [[1000, 49], [5000, 199], [10000, 349], [25000, 699], [50000, 1199], [100000, 1999]]
const BUNDLES := [
	{"title":"Маленький набор", "coins":2000, "boosters":1, "lives":2, "rub":199, "color":Color("2575ba")},
	{"title":"Средний набор", "coins":10000, "boosters":2, "lives":5, "rub":399, "color":Color("7750bc")},
	{"title":"Ультра набор", "coins":25000, "boosters":5, "lives":15, "rub":899, "color":Color("bc5d22")},
]
const INK := Color("382454")

# Из раунда открываем ту же витрину поверх игры. Сцену и музыку не меняем.
var return_to_game: Callable
var top_inset := 0.0
var header := HBoxContainer.new()
var lives := UI.label("", 29)
var coins := UI.label("", 31)
var scroll := ScrollContainer.new()
var feed := VBoxContainer.new()
var notice := UI.label("", 28)
var notice_animation: Tween
var cooldown := false


func _ready() -> void:
	if return_to_game.is_valid():
		process_mode = PROCESS_MODE_ALWAYS
	else:
		Soundtrack.play(get_tree(), preload("res://sounds/pocket_parade.mp3"))
	build_header()
	build_feed()
	update_balance()
	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.autostart = true
	timer.timeout.connect(update_lives)
	add_child(timer)
	header.minimum_size_changed.connect(fit_store, CONNECT_DEFERRED)
	resized.connect(fit_store)
	fit_store()


func build_header() -> void:
	header.name = "Header"
	header.add_theme_constant_override("separation", 13)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(header)
	if not return_to_game.is_valid():
		var back := UI.round_button("Назад", UI.PURPLE, 72, close_shop)
		back.name = "BackButton"
		back.draw.connect(draw_back_arrow.bind(back))
		back.button_down.connect(back.queue_redraw)
		back.button_up.connect(back.queue_redraw)
		header.add_child(back)
	var heart := Control.new()
	heart.custom_minimum_size = Vector2(49, 50)
	heart.draw.connect(func(): UI.draw_heart(heart, heart.size / 2.0, 38))
	header.add_child(UI.currency_chip(heart, lives))
	header.add_child(UI.currency_chip(CoinIcon.make(46), coins))
	var gems := UI.crystal_amount(Progress.crystals(), 30, 43)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.header_style())
	panel.add_child(gems)
	header.add_child(panel)
	for child in header.get_children():
		child.size_flags_vertical = SIZE_SHRINK_CENTER
	if return_to_game.is_valid():
		var close := UI.close_button(close_shop, 72)
		close.name = "Close"
		header.add_child(close)
		var resume := UI.popup_button("Вернуться в игру", UI.ACCEPT, close_shop, Vector2(414, 74), 31)
		resume.name = "BackButton"
		resume.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
		resume.grow_horizontal = GROW_DIRECTION_BOTH
		add_child(resume)
		resume.grab_focus()
	else:
		var title := UI.label("Магазин", 45)
		title.name = "Title"
		title.add_theme_color_override("font_outline_color", Color("2f2c77"))
		title.add_theme_constant_override("outline_size", 9)
		add_child(title)
		title.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)


func fit_store() -> void:
	top_inset = UI.web_safe_vertical(get_viewport(), "top")
	var width := minf(720, size.x)
	header.size = header.get_combined_minimum_size()
	header.scale = Vector2.ONE * minf(1.0, (width - 32) / maxf(header.size.x, 1))
	header.position = Vector2((size.x - header.size.x * header.scale.x) / 2, top_inset + 18)
	if return_to_game.is_valid():
		get_node("BackButton").position = Vector2((size.x - 414) / 2, 102 + top_inset)
	else:
		get_node("Title").position.y = 97 + top_inset
	var y := AWNING_HEIGHT + top_inset
	scroll.position = Vector2((size.x - width) / 2, y)
	scroll.size = Vector2(width, size.y - y - UI.web_safe_vertical(get_viewport(), "bottom"))
	notice.position = Vector2((size.x - notice.size.x) / 2, top_inset + 100)
	queue_redraw()


func build_feed() -> void:
	scroll.name = "ShopScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	scroll.follow_focus = true
	var bar := scroll.get_v_scroll_bar()
	var track := UI.surface(Color("172756"), 5)
	track.content_margin_left = 9
	bar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, UI.surface(Color("8eb6ff"), 5))
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 15)
	margin.add_theme_constant_override("margin_bottom", 40)
	scroll.add_child(margin)
	feed.name = "Catalog"
	feed.add_theme_constant_override("separation", 18)
	margin.add_child(feed)
	add_pass()
	var packs := grid("Пакеты монет")
	for i in COINS.size():
		var pack: Array = COINS[i]
		var item := product(packs, "coins", i, number(pack[0]))
		item.add_child(rubles(pack[1], "Coins%d" % pack[0]))
	var hearts := grid("Жизни")
	var i := 0
	for count in Progress.LIFE_PACKS:
		var title := "%d %s" % [count, "жизнь" if count == 1 else "жизней"]
		var item := product(hearts, "lives", i, title)
		var price := number(Progress.LIFE_PACKS[count])
		var buy := UI.popup_button("", UI.ACCEPT, purchase.bind(count), Vector2(0, 76), 32)
		buy.name = "Lives%d" % count
		buy.mouse_filter = MOUSE_FILTER_PASS
		buy.accessibility_name = "Купить %s за %s монет" % [title, price]
		UI.put_price(buy, price + " @")
		item.add_child(buy)
		i += 1
	add_heading("Наборы")
	for offer in BUNDLES:
		add_bundle(offer)
	notice.name = "Notice"
	notice.size = Vector2(460, 75)
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_stylebox_override("normal", UI.surface(UI.INSET, 20))
	notice.mouse_filter = MOUSE_FILTER_IGNORE
	notice.hide()
	add_child(notice)


static func number(value: int) -> String:
	return "%d %03d" % [value / 1000, value % 1000] if value >= 1000 else str(value)


func add_heading(text: String) -> void:
	var heading := UI.label(text, 34)
	heading.custom_minimum_size.y = 66
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_stylebox_override("normal", UI.surface(Color("1a2257"), 24))
	feed.add_child(heading)


func grid(title: String) -> GridContainer:
	add_heading(title)
	var items := GridContainer.new()
	items.columns = 3
	items.add_theme_constant_override("h_separation", 14)
	items.add_theme_constant_override("v_separation", 16)
	feed.add_child(items)
	return items


func card(parent: Control, color: Color, padding: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_PASS
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(panel)
	var style := UI.surface(color, 24, padding)
	style.border_color = color.darkened(0.28)
	style.border_width_bottom = 6
	style.content_margin_bottom = padding + 6
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	return column


func product(parent: GridContainer, icon: String, tier: int, title: String) -> VBoxContainer:
	var item := card(parent, Color("fff0cb") if icon == "coins" else Color("ffe6ef"), 11)
	item.add_child(Art.make(icon, tier))
	var label := UI.label(title, 32)
	label.add_theme_color_override("font_color", INK)
	item.add_child(label)
	return item


# Цены в рублях пока только для просмотра. У кнопки есть состояние нажатия
# без обработчика платежа, звука, вибрации и выдачи товара.
func rubles(value: int, id: String) -> Button:
	var button := UI.popup_button(number(value) + " ₽", UI.ACCEPT, Callable(), Vector2(0, 76), 32, 16, false)
	button.name = id
	button.mouse_filter = MOUSE_FILTER_PASS
	button.accessibility_name = "%s рублей. Оплата пока недоступна" % number(value)
	return button


func add_pass() -> void:
	var pass_card := card(feed, Color("ffcf61"), 20)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	pass_card.add_child(row)
	row.add_child(Art.make("pass"))
	var text := VBoxContainer.new()
	row.add_child(text)
	var title := UI.label("Панда пропуск", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.add_theme_color_override("font_color", INK)
	text.add_child(title)
	var info := UI.label("×2 к наградам за уровни\nСкорость ×2 навсегда\nПо 5 каждого бустера", 28)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_theme_color_override("font_color", Color("583523"))
	text.add_child(info)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	pass_card.add_child(footer)
	for kind in BoosterBar.KINDS:
		var badge := Control.new()
		badge.mouse_filter = MOUSE_FILTER_IGNORE
		badge.custom_minimum_size = Vector2(74, 76)
		badge.draw.connect(BoosterBar.draw_icon.bind(kind.id, badge, Vector2(37, 38), 30.0))
		footer.add_child(badge)
	footer.add_spacer(false)
	var price := rubles(499, "PandaPass")
	price.custom_minimum_size.x = 244
	footer.add_child(price)


func add_bundle(offer: Dictionary) -> void:
	var column := card(feed, offer.color, 16)
	var prizes := HBoxContainer.new()
	prizes.add_theme_constant_override("separation", 7)
	column.add_child(prizes)
	prize(prizes, "coins", number(offer.coins))
	for kind in BoosterBar.KINDS:
		prize(prizes, kind.id, "×%d" % offer.boosters)
	prize(prizes, "heart", "×%d" % offer.lives)
	var row := HBoxContainer.new()
	column.add_child(row)
	var title := UI.label(offer.title, 33)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(title)
	var price := rubles(offer.rub, "Bundle%d" % offer.coins)
	price.custom_minimum_size.x = 205
	row.add_child(price)


func prize(prizes: HBoxContainer, kind: String, amount: String) -> void:
	var cell := PanelContainer.new()
	cell.mouse_filter = MOUSE_FILTER_PASS
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.add_theme_stylebox_override("panel", UI.surface(Color("19124645"), 17, 7))
	prizes.add_child(cell)
	var column := VBoxContainer.new()
	cell.add_child(column)
	var art := Control.new()
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.custom_minimum_size = Vector2(80, 78)
	art.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(art)
	if kind == "coins":
		var coin := CoinIcon.make(66)
		coin.position = Vector2(7, 6)
		art.add_child(coin)
	elif kind == "heart":
		art.draw.connect(UI.draw_heart.bind(art, Vector2(40, 40), 58.0))
	else:
		art.draw.connect(BoosterBar.draw_icon.bind(kind, art, Vector2(40, 39), 31.0))
	column.add_child(UI.label(amount, 26))


func update_lives() -> void:
	var count := Progress.lives()
	lives.text = str(count)
	if count < Progress.MAX_LIVES:
		lives.text += "  " + Progress.format_wait(Progress.next_life_in())


func update_balance() -> void:
	coins.text = number(Progress.coins())
	update_lives()


func purchase(count: int) -> void:
	if cooldown or is_queued_for_deletion():
		return
	cooldown = true
	if Progress.buy_lives(count):
		update_balance()
		feedback("+%d %s" % [count, "жизнь" if count == 1 else "жизней"])
	else:
		feedback("Не хватает монет")
	await get_tree().create_timer(0.5).timeout
	cooldown = false


func feedback(text: String) -> void:
	if notice_animation:
		notice_animation.kill()
	notice.text = text
	notice.modulate.a = 1.0
	notice.show()
	notice_animation = create_tween()
	notice_animation.tween_interval(1.0)
	notice_animation.tween_property(notice, "modulate:a", 0.0, 0.25)
	notice_animation.tween_callback(notice.hide)


func draw_back_arrow(button: Button) -> void:
	var center := button.size / 2.0 + Vector2(0, 0 if button.button_pressed else -4)
	var points := PackedVector2Array([
		center + Vector2(5, -12), center + Vector2(-7, 0), center + Vector2(5, 12),
	])
	button.draw_polyline(points, Color.WHITE, 7.0, true)
	for point in points:
		button.draw_circle(point, 3.5, Color.WHITE, true, -1.0, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.POPUP_DIM if return_to_game.is_valid() else Color("28336d"))
	var stripes := maxi(5, roundi(size.x / 104.0))
	var width := size.x / stripes
	var radius := roundi(width * 0.45)
	for index in stripes:
		var color: Color = CANOPY_COLORS[index % CANOPY_COLORS.size()]
		var x := index * width
		var hem := StyleBoxFlat.new()
		hem.bg_color = color.darkened(0.28)
		hem.corner_radius_bottom_left = radius
		hem.corner_radius_bottom_right = radius
		draw_style_box(hem, Rect2(x, 0, width + 0.5, top_inset + AWNING_HEIGHT))
		var fabric := hem.duplicate() as StyleBoxFlat
		fabric.bg_color = color
		draw_style_box(fabric, Rect2(x, 0, width + 0.5, top_inset + AWNING_HEIGHT - 9))
		draw_rect(Rect2(x + 2, 0, width - 3, 80), Color(1, 1, 1, 0.10))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_shop()


func close_shop() -> void:
	if is_queued_for_deletion():
		return
	if return_to_game.is_valid():
		hide()
		queue_free()
		return_to_game.call()
		return
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
