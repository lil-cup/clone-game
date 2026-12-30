extends Control

const FieldWarmup := preload("res://scripts/field_warmup.gd")

# Меню создаём только после согласия. Возврат из игры открывает меню напрямую.
const MENU := preload("res://scenes/menu.tscn")
const Wallpaper := preload("res://scripts/wallpaper.gd")
const CONSENT_KEY := "consent_version"
const CONSENT_VERSION := 1
const INTRO := "Внимательно прочитайте следующие соглашения и Положения о правах на данные. Если вы согласны со всеми условиями, нажмите «Принять и продолжить»."
const DOCUMENTS := ["Политика конфиденциальности", "Лицензионное соглашение", "Информация о Cookies"]
const NOTICE := "Нажимая на кнопку «Принять и продолжить», вы также соглашаетесь с тем, что мы используем сервис аналитики посещения «Яндекс.Метрика» и «Вебвизор» для анализа и улучшения пользовательского опыта. Если вы не согласны с условиями, вам нужно закрыть наш ресурс."
const TEXT_FONT := preload("res://fonts/Inter-Regular.otf")
const TEXT_SIZE := 21
const INK := Color("333333")
const CORAL := Color("ef4854")
const CARD_WIDTH := 508
const PAD_TOP := 18
const PAD_BOTTOM := 20
const GAP := 25
const BUTTON_HEIGHT := 69
const TEXT_HEIGHT := 358

var card: PanelContainer
var scroll: ScrollContainer
var copy: VBoxContainer
var accept_button: Button


# При повторном входе ждём уже готовое меню, при первом — окно согласия.
static func signal_first_frame() -> void:
	var backdrop := JavaScriptBridge.get_interface("gameBackdrop")
	if backdrop != null and backdrop.firstFrame != null:
		RenderingServer.frame_post_draw.connect(func(): backdrop.firstFrame(), CONNECT_ONE_SHOT)


func _ready() -> void:
	# Общий корень живёт и при немедленном переходе в меню с сохранённым согласием.
	if FieldWarmup.materials.is_empty():
		get_tree().root.add_child.call_deferred(FieldWarmup.new())
	if Progress.read(CONSENT_KEY) == CONSENT_VERSION:
		if OS.has_feature("web"):
			get_tree().scene_changed.connect(signal_first_frame, CONNECT_ONE_SHOT)
		open_menu.call_deferred()
		return
	if OS.has_feature("web"):
		signal_first_frame()
		# Нажатие «Принять» уже разблокирует звук в браузере.
		var audio := JavaScriptBridge.get_interface("pandaAudio")
		if audio != null and audio.useConsentGesture != null:
			audio.useConsentGesture()

	var wallpaper := Wallpaper.new()
	wallpaper.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	wallpaper.apply(Wallpaper.current_id())
	add_child(wallpaper)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.color = Color("10183085")
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	card = PanelContainer.new()
	var panel := UI.surface(Color.WHITE, 32, 33)
	panel.content_margin_top = PAD_TOP
	panel.content_margin_bottom = PAD_BOTTOM
	panel.shadow_color = Color("0d163738")
	panel.shadow_size = 16
	panel.shadow_offset = Vector2(0, 6)
	card.add_theme_stylebox_override("panel", panel)
	card.custom_minimum_size.x = CARD_WIDTH
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", GAP)
	card.add_child(column)

	scroll = preload("res://scripts/smooth_scroll.gd").new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := scroll.get_v_scroll_bar()
	var track := UI.surface(Color("eef0f5"), 4)
	track.content_margin_left = 5
	bar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, UI.surface(Color("c4c7cc"), 4))
	column.add_child(scroll)
	copy = VBoxContainer.new()
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.add_theme_constant_override("separation", 6)
	scroll.add_child(copy)
	copy.add_child(paragraph(INTRO))
	var documents := VBoxContainer.new()
	documents.add_theme_constant_override("separation", 0)
	for title in DOCUMENTS:
		documents.add_child(paragraph(title, TEXT_SIZE, CORAL))
	documents.add_child(paragraph("Документы пока недоступны", 18, Color("6b6c71")))
	copy.add_child(documents)
	copy.add_child(paragraph(NOTICE))

	accept_button = Button.new()
	accept_button.name = "Accept"
	accept_button.text = "Принять и продолжить"
	accept_button.custom_minimum_size.y = BUTTON_HEIGHT
	var button_font := FontVariation.new()
	button_font.base_font = TEXT_FONT
	button_font.variation_embolden = 0.4
	accept_button.add_theme_font_override("font", button_font)
	accept_button.add_theme_font_size_override("font_size", 24)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		accept_button.add_theme_color_override(state, Color.WHITE)
	accept_button.add_theme_stylebox_override("normal", UI.surface(CORAL, 29))
	accept_button.add_theme_stylebox_override("hover", UI.surface(CORAL.darkened(0.04), 29))
	accept_button.add_theme_stylebox_override("pressed", UI.surface(CORAL.darkened(0.12), 29))
	accept_button.add_theme_stylebox_override("focus", UI.focus_ring())
	accept_button.pressed.connect(accept_terms, CONNECT_ONE_SHOT)
	column.add_child(accept_button)
	get_viewport().size_changed.connect(fit_height)
	fit_height()


func paragraph(text: String, font_size := TEXT_SIZE, color := INK) -> Label:
	var label := UI.label(text, font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", TEXT_FONT)
	label.add_theme_constant_override("line_spacing", 4)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	return label


func fit_height() -> void:
	var viewport := get_viewport()
	var inset := maxf(UI.web_safe_vertical(viewport, "top"), UI.web_safe_vertical(viewport, "bottom"))
	var available := viewport.get_visible_rect().size.y - 2 * (inset + 24) - PAD_TOP - PAD_BOTTOM - GAP - BUTTON_HEIGHT
	scroll.custom_minimum_size.y = minf(TEXT_HEIGHT, available)


func accept_terms() -> void:
	Progress.write(CONSENT_KEY, CONSENT_VERSION)
	open_menu()


func open_menu() -> void:
	# Повторное открытие меню из раунда сюда не попадает.
	if OS.has_feature("web") and Progress.test_config == null and Progress.read(CONSENT_KEY) == CONSENT_VERSION:
		get_tree().scene_changed.connect(Metrika.start, CONNECT_ONE_SHOT)
	get_tree().change_scene_to_packed(MENU)
