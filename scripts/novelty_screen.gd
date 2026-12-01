class_name NoveltyScreen
extends Control

# «Новинка!» — знакомство с новым видом стрелка перед уровнем.
# Затемнение, крупный заголовок, за стрелком крутятся лучи, внизу пояснение и «Далее».

const RAYS := Color(0.75, 0.6, 1.0)
const BOX_SIZE := Vector2(250, 210)

# Что показываем: скрытого стрелка или связанную пару.
const HIDDEN := 0
const LINKED := 1
const PAIR := [Level.COLORS["P"], Level.COLORS["Y"]]

var kind := HIDDEN

var content: Control
var rays: Control
var picture: Node2D  # Node2D, а не Control: контролы стоят на целых пикселях, и покачивание дёргалось
var title: Label
var button: Button
var on_close: Callable


static func make(text: String, what: int, closed: Callable) -> NoveltyScreen:
	var screen := NoveltyScreen.new()
	screen.kind = what
	screen.on_close = closed
	screen.build(text)
	return screen


func build(text: String) -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	process_mode = PROCESS_MODE_ALWAYS  # игра под ним стоит на паузе

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(PRESET_FULL_RECT)
	add_child(dim)

	content = Control.new()
	content.set_anchors_preset(PRESET_CENTER)
	content.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(content)

	rays = Control.new()
	rays.position = Vector2(0, -60)
	rays.draw.connect(func(): draw_rays(rays))
	content.add_child(rays)

	picture = Node2D.new()
	picture.position = Vector2(0, -60)
	picture.draw.connect(func(): draw_mystery(picture) if kind == HIDDEN else draw_pair(picture))
	content.add_child(picture)

	title = outlined("Новинка!", 96, 22)
	title.size = Vector2(700, 130)
	title.position = Vector2(-350, -390)
	title.pivot_offset = title.size / 2.0
	content.add_child(title)

	var caption := outlined(text, 34, 10)
	caption.size = Vector2(700, 100)
	caption.position = Vector2(-350, 140)
	content.add_child(caption)

	button = UI.button("Далее", UI.GREEN, close, Vector2(420, 120), 60, 34)
	button.add_theme_color_override("font_outline_color", ResultScreen.OUTLINE)
	button.add_theme_constant_override("outline_size", 14)
	button.position = Vector2(-210, 290)
	button.pivot_offset = Vector2(210, 60)
	content.add_child(button)


func outlined(text: String, font_size: int, outline: int) -> Label:
	var l := UI.label(text, font_size)
	l.uppercase = font_size >= 90
	l.add_theme_color_override("font_outline_color", ResultScreen.OUTLINE)
	l.add_theme_constant_override("outline_size", outline)
	return l


func close() -> void:
	button.disabled = true
	if on_close.is_valid():
		on_close.call()
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.2)
	t.tween_callback(queue_free)


# ---------- Анимация ----------

func _ready() -> void:
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)
	title.scale = Vector2.ZERO
	picture.scale = Vector2.ZERO
	button.scale = Vector2.ZERO
	var t := create_tween()
	t.tween_property(title, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(picture, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(button, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Стрелок покачивается, будто прячется.
	t.tween_callback(func():
		var wobble := picture.create_tween().set_loops()
		wobble.tween_property(picture, "rotation", 0.06, 0.8).set_trans(Tween.TRANS_SINE)
		wobble.tween_property(picture, "rotation", -0.06, 0.8).set_trans(Tween.TRANS_SINE))


func _process(delta: float) -> void:
	rays.rotation += delta * 0.3


# ---------- Рисование ----------

func draw_rays(c: Control) -> void:
	var clear := Color(RAYS, 0.0)
	for i in 14:
		var angle := TAU * i / 14
		var half := TAU / 14 * 0.22
		var points := PackedVector2Array([Vector2.ZERO, Vector2.from_angle(angle - half) * 420.0, Vector2.from_angle(angle + half) * 420.0])
		c.draw_polygon(points, PackedColorArray([Color(RAYS, 0.45), clear, clear]))
	for k in 5:
		c.draw_circle(Vector2.ZERO, 50.0 * (5 - k), Color(RAYS, 0.07))


# Скрытая панда со знаком вопроса поверх мордочки.
func draw_mystery(c: CanvasItem) -> void:
	draw_shooter(c, Vector2.ZERO, BOX_SIZE, Shooter.MYSTERY)
	# Вопросы рисуем прямо на картинке, а не надписями: надписи — контролы и при покачивании дёргались бы.
	var font: Font = preload("res://fonts/nunito_ui.tres")
	for mark in [[Vector2(-40, -10), 96], [Vector2(70, -70), 46], [Vector2(-95, 45), 38], [Vector2(80, 40), 40]]:
		var size: int = mark[1]
		var at: Vector2 = mark[0] + Vector2(-60, size * 0.36)
		c.draw_string_outline(font, at, "?", HORIZONTAL_ALIGNMENT_CENTER, 120, size, 12, Shooter.MYSTERY.darkened(0.45))
		c.draw_string(font, at, "?", HORIZONTAL_ALIGNMENT_CENTER, 120, size, Color(1, 1, 1, 0.85))


# У пары виден общий соединитель, а мордочки остаются открытыми.
func draw_pair(c: CanvasItem) -> void:
	var left := Vector2(-108, -15)
	var right := Vector2(108, 24)
	var joint := PackedVector2Array()
	var from := left + Vector2(32, -55)
	var to := right + Vector2(-30, -55)
	var control := Vector2(4, -150)
	for i in 25:
		var t := i / 24.0
		joint.append(from.lerp(control, t).lerp(control.lerp(to, t), t))
	c.draw_polyline(joint, ResultScreen.OUTLINE, 31, true)
	c.draw_polyline(joint, Color("8851db"), 22, true)
	c.draw_polyline(UI.shift(joint, Vector2(0, -4)), Color("d8a7ff"), 6, true)
	var clasp := joint[12]
	c.draw_circle(clasp, 18, ResultScreen.OUTLINE, true, -1.0, true)
	c.draw_circle(clasp, 13, Color("ffc942"), true, -1.0, true)
	c.draw_circle(clasp + Vector2(-3, -4), 4, Color("fff3b1"), true, -1.0, true)

	draw_linked_panda(c, left, PAIR[0])
	draw_linked_panda(c, right, PAIR[1])


func draw_linked_panda(c: CanvasItem, center: Vector2, color: Color) -> void:
	var box := Vector2(166, 148)
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = color.darkened(0.30)
	shadow.border_color = ResultScreen.OUTLINE
	shadow.set_border_width_all(5)
	shadow.set_corner_radius_all(40)
	shadow.anti_aliasing = true
	c.draw_style_box(shadow, Rect2(center - box / 2.0 + Vector2(6, 14), box))
	for side in [-1, 1]:
		var paw := center + Vector2(42 * side, 79)
		c.draw_circle(paw, 21, ResultScreen.OUTLINE, true, -1.0, true)
		c.draw_circle(paw, 16, color.darkened(0.14), true, -1.0, true)
		c.draw_circle(paw + Vector2(-2, -3), 9, color.lightened(0.32), true, -1.0, true)
	draw_shooter(c, center, box, color)


func draw_shooter(c: CanvasItem, center: Vector2, box: Vector2, color: Color) -> void:
	var ink := ResultScreen.OUTLINE
	var ear_radius := box.x * 0.105
	for side in [-1, 1]:
		var ear := center + Vector2(box.x * 0.32 * side, -box.y * 0.49)
		c.draw_circle(ear, ear_radius + 5, ink, true, -1.0, true)
		c.draw_circle(ear, ear_radius, color.lightened(0.13), true, -1.0, true)
		c.draw_circle(ear + Vector2(-4, -5), ear_radius * 0.32, color.lightened(0.55), true, -1.0, true)

	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = ink
	style.set_border_width_all(5)
	style.set_corner_radius_all(roundi(box.y * 0.26))
	style.anti_aliasing = true
	c.draw_style_box(style, Rect2(center - box / 2.0, box))
	c.draw_line(center + box * Vector2(-0.25, -0.37), center + box * Vector2(0.13, -0.37), color.lightened(0.52), box.y * 0.04, true)

	for side in [-1, 1]:
		var eye := center + box * Vector2(0.195 * side, -0.035)
		draw_face_oval(c, eye, box * Vector2(0.115, 0.158), -side * 0.22, color.darkened(0.57))
		c.draw_circle(eye, box.y * 0.055, ink, true, -1.0, true)
		c.draw_circle(eye + box * Vector2(-0.02, -0.025), box.y * 0.020, Color.WHITE, true, -1.0, true)

	var muzzle := center + box * Vector2(0, 0.21)
	draw_face_oval(c, muzzle, box * Vector2(0.18, 0.13), 0.0, color.lightened(0.47))
	draw_face_oval(c, muzzle - box * Vector2(0, 0.04), box * Vector2(0.053, 0.034), 0.0, ink)
	var smile := PackedVector2Array([
		muzzle + box * Vector2(-0.043, 0.028), muzzle + box * Vector2(-0.023, 0.052),
		muzzle + box * Vector2(0, 0.060), muzzle + box * Vector2(0.023, 0.052),
		muzzle + box * Vector2(0.043, 0.028),
	])
	c.draw_polyline(smile, ink, box.y * 0.014, true)


# Рисуем овал сразу нужного размера, чтобы сглаживание не растягивалось вместе с ним.
func draw_face_oval(c: CanvasItem, center: Vector2, radii: Vector2, angle: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 32:
		var offset := Vector2.from_angle(TAU * i / 32.0) * radii
		points.append(center + offset.rotated(angle))
	UI.smooth_polygon(c, points, color, 1.0)
