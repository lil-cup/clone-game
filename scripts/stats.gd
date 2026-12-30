extends VBoxContainer

const Campaign := preload("res://scripts/campaign.gd")
const GOLD := Color("ffda70")
const MUTED := Color("d2e3ff")
const SIZE := 10
const TITLES := {
	"launch": "Запуск панды", "charges": "Заряды панды", "reserve": "Запас",
	"extra_slot": "Дополнительное место", "pick": "Выбор панды", "shuffle": "Перемешивание",
	"hidden": "Скрытые панды", "pair": "Пары панд", "timer": "Таймер",
	"triple": "Тройки панд", "deep_queue": "Глубокая очередь", "quad": "Четвёрки панд",
	"quint": "Пятёрки панд",
}
var done: int
var events: Array = []
var tabs := HBoxContainer.new()
var body := VBoxContainer.new()
var pages := [0, 0, 0]


func _init(completed: int, shop_from: int) -> void:
	done = clampi(completed, 0, Level.count())
	pages[2] = floori(float(mini(done, Level.count() - 1)) / SIZE)
	for n in range(1, Level.count() + 1):
		var key := Campaign.lesson_at(n)
		if key != "":
			var title: String = TITLES[key] if TITLES.has(key) else Tutorial.MESSAGES[key][0]
			events.append([n, title])
		if n == Progress.FREE_LEVELS + 1:
			events.append([n, "Потеря жизни при проигрыше"])
		if n == Progress.DAILY_REWARDS_FROM:
			events.append([n, "Ежедневные награды"])
		if n == Progress.SPEED_FROM:
			events.append([n, "Пробная скорость ×2"])
		if n == shop_from:
			events.append([n, "Магазин"])
	custom_minimum_size.x = 552
	add_theme_constant_override("separation", 14)
	add_child(tabs)
	add_child(body)
	body.add_theme_constant_override("separation", 6)
	var names := ["Прогресс", "Открытия", "Уровни"]
	for i in names.size():
		var tab := UI.popup_button(names[i], UI.ROW, show_tab.bind(i), Vector2(180, 76), 29, 20)
		tab.add_theme_stylebox_override("disabled", UI.surface(UI.ACCEPT, 20))
		tab.add_theme_color_override("font_disabled_color", Color.WHITE)
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tabs.add_child(tab)
	show_tab(0)


func clear_body() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()


func row(left: String, right: String, color := Color.WHITE, accent := MUTED) -> void:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 56
	var name_label := UI.label(left, 29)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.add_theme_color_override("font_color", color)
	line.add_child(name_label)
	var value := UI.label(right, 28)
	value.add_theme_color_override("font_color", accent)
	line.add_child(value)
	body.add_child(line)


func show_tab(index: int) -> void:
	clear_body()
	for i in tabs.get_child_count():
		tabs.get_child(i).disabled = i == index
	if index == 0:
		summary()
		return
	var count := events.size() if index == 1 else Level.count()
	var page: int = pages[index]
	var first := page * SIZE
	var last := mini(first + SIZE, count)
	for i in range(first, last):
		if index == 1:
			var n: int = events[i][0]
			row("№%d" % n, events[i][1], GOLD if n <= done + 1 else MUTED, Color.WHITE)
		else:
			var tier := Level.display_difficulty(i)
			var seconds: int = Campaign.describe(i + 1).seconds
			var label := "№%d" % (i + 1)
			if seconds:
				label += "   %d:%02d" % [floori(seconds / 60.0), seconds % 60]
			var status := "Пройден" if i < done else ("Сейчас" if i == done else "Впереди")
			row(label + "  " + Level.DIFFICULTY_NAMES[tier], status,
				UI.DIFFICULTY_COLORS[tier].lightened(0.44), GOLD if i == done else MUTED)
	var nav := HBoxContainer.new()
	body.add_child(nav)
	var back := UI.popup_button("Назад", UI.PURPLE, go.bind(index, page - 1), Vector2(145, 76), 29)
	back.disabled = first == 0
	nav.add_child(back)
	if index == 2:
		var jump := UI.popup_button("%d–%d ▾" % [first + 1, last], UI.ROW, ranges, Vector2(230, 76), 30)
		jump.size_flags_horizontal = SIZE_EXPAND_FILL
		nav.add_child(jump)
	else:
		var page_label := UI.label("%d / %d" % [page + 1, ceili(float(count) / SIZE)], 30)
		page_label.size_flags_horizontal = SIZE_EXPAND_FILL
		nav.add_child(page_label)
	var next := UI.popup_button("Далее", UI.PURPLE, go.bind(index, page + 1), Vector2(145, 76), 29)
	next.disabled = last == count
	nav.add_child(next)


func go(index: int, page: int) -> void:
	pages[index] = page
	show_tab(index)


func ranges() -> void:
	clear_body()
	body.add_child(UI.label("Выбери уровни", 32))
	var grid := GridContainer.new()
	grid.columns = 4
	body.add_child(grid)
	for start in range(0, Level.count(), SIZE):
		var page := floori(float(start) / SIZE)
		var color := UI.GREEN if page == pages[2] else UI.ROW
		var title := "%d–%d" % [start + 1, mini(start + SIZE, Level.count())]
		var jump := UI.popup_button(title, color, go.bind(2, page), Vector2(142, 90), 26, 18)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var style := jump.get_theme_stylebox(state) as StyleBoxFlat
			style.content_margin_left = 6
			style.content_margin_right = 6
		grid.add_child(jump)


func summary() -> void:
	var totals := [0, 0, 0, 0]
	var passed := [0, 0, 0, 0]
	var timers := 0
	var cleared := 0
	var variants := 0
	for i in Level.count():
		var data := Campaign.describe(i + 1)
		var tier := Level.display_difficulty(i)
		totals[tier] += 1
		variants += data.variants
		if i < done:
			passed[tier] += 1
		if data.seconds:
			timers += 1
			cleared += int(i < done)
	row("Пройдено %d из %d" % [done, Level.count()], "%d%%" % floori(100.0 * done / Level.count()), Color.WHITE, GOLD)
	var bar := ProgressBar.new()
	bar.max_value = Level.count()
	bar.value = done
	bar.show_percentage = false
	bar.custom_minimum_size.y = 16
	for key in ["background", "fill"]:
		var style := StyleBoxFlat.new()
		style.bg_color = UI.ACCENT if key == "fill" else UI.INSET
		style.set_corner_radius_all(8)
		bar.add_theme_stylebox_override(key, style)
	body.add_child(bar)
	for tier in [0, 3, 1, 2]:
		row(Level.DIFFICULTY_NAMES[tier], "%d / %d" % [passed[tier], totals[tier]], UI.DIFFICULTY_COLORS[tier].lightened(0.44))
	row("С таймером", "%d / %d" % [cleared, timers])
	row("Раскладок в игре", str(variants))
	row("Ежедневных наград", str(Progress.read("daily_count")))
	for event in events:
		if event[0] > done + 1:
			row("Далее · №%d" % event[0], event[1], GOLD, Color.WHITE)
			return
	row("Все механики открыты", "", GOLD)
