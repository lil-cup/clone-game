extends Control

const Soundtrack := preload("res://scripts/soundtrack.gd")
const Art := preload("res://scripts/shop_art.gd")
const Finish := preload("res://scripts/shop_finish.gd")
const AWNING_HEIGHT := 182.0
const COINS := [[1000, 49], [5000, 199], [10000, 349], [25000, 699], [50000, 1199], [100000, 1999]]
const BUNDLES := [
	{"title":"Маленький набор", "coins":2000, "boosters":1, "lives":2, "rub":199, "color":Color("00aff9")},
	{"title":"Средний набор", "coins":10000, "boosters":2, "lives":5, "rub":399, "color":Color("af36f7")},
	{"title":"Ультра набор", "coins":25000, "boosters":5, "lives":15, "rub":899, "color":Color("ff9716")},
]

# Из раунда открываем ту же витрину поверх игры. Сцену и музыку не меняем.
var return_to_game: Callable
var exit_button := UI.close_button(close_shop, 80)
var top_inset := 0.0
var header := HBoxContainer.new()
var lives := UI.label("", 29)
var coins := UI.label("", 31)
var scroll := preload("res://scripts/smooth_scroll.gd").new()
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
	exit_button.name = "Close"
	exit_button.accessibility_name = "Вернуться в игру" if return_to_game.is_valid() else "Закрыть магазин"
	add_child(exit_button)
	var title := UI.label("Магазин", 50)
	title.name = "Title"
	Finish.typeface(title, Color("133476"), 11)
	add_child(title)
	title.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)


func fit_store() -> void:
	top_inset = UI.web_safe_vertical(get_viewport(), "top")
	var width := minf(720, size.x)
	header.size = header.get_combined_minimum_size()
	exit_button.position = Vector2(size.x - exit_button.size.x - 16, top_inset + 11)
	var room := minf(width - 135, exit_button.position.x - 32)
	var factor := minf(1.0, room / maxf(header.size.x, 1))
	header.scale = Vector2.ONE * factor
	var x := minf((size.x - header.size.x * factor) / 2, exit_button.position.x - 18 - header.size.x * factor)
	header.position = Vector2(x, top_inset + 48 - header.size.y * factor * 0.5)
	get_node("Title").position.y = 85 + top_inset
	var y := AWNING_HEIGHT + top_inset
	scroll.position = Vector2((size.x - width) / 2, y)
	scroll.size = Vector2(width, size.y - y - UI.web_safe_vertical(get_viewport(), "bottom"))
	notice.position = Vector2((size.x - notice.size.x) / 2, top_inset + 100)
	queue_redraw()


func build_feed() -> void:
	scroll.name = "ShopScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var bar := scroll.get_v_scroll_bar()
	var track := UI.surface(Color("03165762"), 5)
	track.content_margin_left = 7
	bar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, UI.surface(Color("86e6ffbc"), 5))
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 13)
	margin.add_theme_constant_override("margin_bottom", 40)
	scroll.add_child(margin)
	feed.name = "Catalog"
	feed.add_theme_constant_override("separation", 21)
	margin.add_child(feed)
	add_pass()
	var packs := grid("Пакеты монет")
	for i in COINS.size():
		var pack: Array = COINS[i]
		var item := product(packs, "coins", i, number(pack[0]))
		item.add_child(rubles(pack[1], "Coins%d" % pack[0], number(pack[0]) + " монет"))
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
		Finish.typeface(buy, Color("093739"))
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
	var heading := UI.label(text, 36)
	heading.custom_minimum_size.y = 69
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Finish.typeface(heading)
	var layer := Finish.background(heading)
	layer.draw.connect(Finish.banner.bind(layer))
	feed.add_child(heading)


func grid(title: String) -> GridContainer:
	add_heading(title)
	var items := GridContainer.new()
	items.columns = 3
	items.add_theme_constant_override("h_separation", 14)
	items.add_theme_constant_override("v_separation", 16)
	feed.add_child(items)
	return items


func card(parent: Control, color: Color, padding: int, well := Color.TRANSPARENT) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_PASS
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(panel)
	var style := StyleBoxEmpty.new()
	style.set_content_margin_all(padding)
	style.content_margin_top = 18 if well.a > 0 else padding
	style.content_margin_bottom = 0 if well.a > 0 else padding + 6
	panel.add_theme_stylebox_override("panel", style)
	panel.draw.connect(Finish.frame.bind(panel, color, well))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	return column


func product(parent: GridContainer, icon: String, tier: int, title: String) -> VBoxContainer:
	var item := card(parent, Finish.GOLD if icon == "coins" else Finish.PINK, 12,
			Finish.PAPER if icon == "coins" else Finish.ROSE)
	item.add_theme_constant_override("separation", 4)
	item.add_child(Art.make(icon, tier))
	var label := UI.label(title, 31 if icon == "lives" else 36)
	Finish.typeface(label, Finish.EDGE, 9)
	item.add_child(label)
	return item


func shop_source() -> String:
	return "Уровень" if return_to_game.is_valid() else "Меню"


# До подключения платежей нажатие сообщает только об интересе к товару.
func ruble_click(item: String) -> void:
	Metrika.shop(item, shop_source(), "Оплата недоступна")


func rubles(value: int, id: String, title: String) -> Button:
	var button := UI.popup_button(number(value) + " ₽", UI.ACCEPT, Callable(), Vector2(0, 76), 32, 16, false)
	button.pressed.connect(ruble_click.bind(title + " · " + button.text))
	Finish.typeface(button, Color("093739"))
	button.name = id
	button.mouse_filter = MOUSE_FILTER_PASS
	button.accessibility_name = "%s рублей. Оплата пока недоступна" % number(value)
	return button


func benefit_art(index: int, diameter: int) -> Control:
	var art := Control.new()
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.size_flags_horizontal = SIZE_SHRINK_CENTER
	art.size_flags_vertical = SIZE_SHRINK_CENTER | SIZE_EXPAND
	art.custom_minimum_size = Vector2.ONE * diameter
	if index == 0:
		art.add_child(CoinIcon.make(diameter))
	elif index == 1:
		var speed := TextureRect.new()
		speed.texture = UI.SPEED_ICON
		speed.mouse_filter = MOUSE_FILTER_IGNORE
		speed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		speed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		speed.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		speed.size = Vector2.ONE * diameter * 1.28
		speed.position = (art.custom_minimum_size - speed.size) / 2.0
		art.add_child(speed)
	else:
		var gap := diameter * 0.97
		art.custom_minimum_size.x += gap * (BoosterBar.KINDS.size() - 1)
		art.draw.connect(func():
			for i in BoosterBar.KINDS.size():
				var center := Vector2(diameter / 2.0 + gap * i, diameter / 2.0)
				BoosterBar.draw_icon(BoosterBar.KINDS[i].id, art, center, diameter * 0.47))
	return art


func add_pass() -> void:
	var pass_card := card(feed, Finish.PASS, 24)
	pass_card.add_theme_constant_override("separation", 14)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	pass_card.add_child(top)
	var ticket := Art.make("pass")
	ticket.custom_minimum_size = Vector2(116, 77)
	top.add_child(ticket)
	var title := UI.label("Панда пропуск", 40)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Finish.typeface(title, Color("83340d"), 8)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	var price := rubles(499, "PandaPass", title.text)
	price.custom_minimum_size.x = 174
	top.add_child(price)
	var benefits := HBoxContainer.new()
	benefits.name = "PassBenefits"
	benefits.add_theme_constant_override("separation", 10)
	pass_card.add_child(benefits)
	var labels := ["х2 награды\nза уровни", "Бустер\nскорости", "По 5 шт. каждого\nбустера."]
	for i in labels.size():
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		tile.mouse_filter = MOUSE_FILTER_PASS
		tile.add_theme_stylebox_override("panel", UI.surface(Finish.PAPER, 19, 12))
		benefits.add_child(tile)
		tile.size_flags_stretch_ratio = [1.0, 0.89, 1.4][i]
		var stack := VBoxContainer.new()
		tile.add_child(stack)
		stack.add_theme_constant_override("separation", 8)
		stack.add_child(benefit_art(i, 75 if i < 2 else 67))
		var info := UI.label(labels[i], 26)
		info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		info.add_theme_constant_override("line_spacing", -5)
		info.add_theme_color_override("font_color", Color("632606"))
		stack.add_child(info)


func add_bundle(offer: Dictionary) -> void:
	var column := card(feed, offer.color, 22)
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
	Finish.typeface(title)
	row.add_child(title)
	var price := rubles(offer.rub, "Bundle%d" % offer.coins, offer.title)
	price.custom_minimum_size.x = 205
	row.add_child(price)


func prize(prizes: HBoxContainer, kind: String, amount: String) -> void:
	var cell := PanelContainer.new()
	cell.mouse_filter = MOUSE_FILTER_PASS
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.add_theme_stylebox_override("panel", UI.surface(Color("150d6354"), 17, 7))
	prizes.add_child(cell)
	var column := VBoxContainer.new()
	cell.add_child(column)
	var art := Control.new()
	art.name = "Reward_" + kind
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.custom_minimum_size = Vector2(80, 78)
	art.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(art)
	if kind == "coins":
		var coin := CoinIcon.make(62)
		art.add_child(coin)
		coin.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	elif kind == "heart":
		art.draw.connect(UI.draw_heart.bind(art, art.custom_minimum_size / 2.0, 56.0))
	else:
		art.draw.connect(BoosterBar.draw_icon.bind(kind, art, Vector2(40, 39), 31.0))
	var count := UI.label(amount, 26)
	Finish.typeface(count, Finish.EDGE, 5)
	column.add_child(count)


func update_lives() -> void:
	var count := Progress.lives()
	lives.text = str(count)
	if count < Progress.MAX_LIVES:
		lives.text += "  " + Progress.format_wait(Progress.next_life_in())


func update_balance() -> void:
	coins.text = number(Progress.coins())
	update_lives()


func purchase(count: int) -> void:
	if is_queued_for_deletion() or not Progress.LIFE_PACKS.has(count):
		return
	var title := "%d %s" % [count, "жизнь" if count == 1 else "жизней"]
	var item := title + " · " + number(Progress.LIFE_PACKS[count]) + " монет"
	if cooldown:
		Metrika.shop(item, shop_source(), "Повторное нажатие")
		return
	cooldown = true
	var bought := Progress.buy_lives(count)
	Metrika.shop(item, shop_source(), "Куплено" if bought else "Не хватает монет")
	if bought:
		Metrika.lives(count, shop_source())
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


func _draw() -> void:
	Finish.canopy(self, top_inset + AWNING_HEIGHT)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_shop("Назад")


func close_shop(method := "Крестик") -> void:
	if is_queued_for_deletion():
		return
	Metrika.shop("Закрыть", shop_source(), method)
	if return_to_game.is_valid():
		hide()
		queue_free()
		return_to_game.call()
		return
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
