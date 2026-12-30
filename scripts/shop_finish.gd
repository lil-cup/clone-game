extends RefCounted

# Объёмные поверхности витрины. Рисуются один раз при смене размера или состояния.
const EDGE := Color("151441")
const GOLD := Color("ffae13")
const PINK := Color("ff5299")
const PASS := Color("ffbb22")
const GREEN := Color("1deb53")
const RED := Color("ff425d")
const HEADING := Color("4933bd")
const BACK := Color("154893")
const CANOPY := [Color("058eff"), Color("00e6eb")]
const PAPER := Color("fff3ce")
const ROSE := Color("ffe6ee")


static func slab(c: CanvasItem, r: Rect2, radius: int, color: Color) -> void:
	c.draw_style_box(UI.surface(color, radius), r)


# У вершин общий линейный градиент. Под ним видны сглаженные края рамки.
static func gradient(c: CanvasItem, rect: Rect2, radius: float, top: Color, bottom: Color) -> void:
	if rect.size.x < 2 or rect.size.y < 2:
		return
	if radius == 0:
		c.draw_polygon([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
				Vector2(rect.position.x, rect.end.y)], [top, top, bottom, bottom])
		return
	# Оставляем между дугами прямой участок без совпадающих вершин.
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5 - 0.5)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 4:
		var offset := Vector2(1 if i == 0 or i == 3 else -1, 1 if i < 2 else -1)
		var center := rect.get_center() + offset * (rect.size * 0.5 - Vector2.ONE * r)
		for j in 9:
			var p := center + Vector2.RIGHT.rotated((i + j / 8.0) * PI / 2.0) * r
			points.append(p)
			colors.append(top.lerp(bottom, (p.y - rect.position.y) / rect.size.y))
	c.draw_polygon(points, colors)


static func sparkle(c: CanvasItem, center: Vector2, radius: float, color := Color.WHITE) -> void:
	var p := PackedVector2Array()
	for i in 8:
		p.append(center + Vector2.UP.rotated(i * PI / 4) * radius * (1 if i % 2 == 0 else 0.34))
	UI.smooth_polygon(c, p, color, 1)


static func rim(c: CanvasItem, r: Rect2, radius: float, color: Color) -> void:
	var corner := r.position + Vector2.ONE * radius
	c.draw_arc(corner, radius, 3.42, 4.65, 14, color, 4.5, true)
	c.draw_line(corner + Vector2(3, -radius), corner + Vector2(16, -radius), color, 4, true)


static func frame(c: Control, color: Color, inner: Color) -> void:
	var rect := Rect2(Vector2.ZERO, c.size)
	var face := rect.grow(-4)
	face.size.y -= 9
	slab(c, Rect2(0, 6, c.size.x, c.size.y), 32, Color("04113b66"))
	slab(c, rect, 32, EDGE)
	slab(c, rect.grow(-4), 28, color.darkened(0.38))
	gradient(c, face, 28, color.lightened(0.58), color)
	gradient(c, face.grow(-4), 24, color.lightened(0.17), color.darkened(0.05))
	if inner.a > 0:
		var well := face.grow(-10)
		well.size.y -= 38
		slab(c, well, 21, color.darkened(0.36))
		gradient(c, well.grow(-3), 18, inner.lightened(0.58), inner)
		# Отражение по краю углубления под товаром.
		var a := well.position + Vector2(20, 6)
		c.draw_line(a, a + Vector2(well.size.x - 40, 0), Color("ffffffcc"), 3, true)
	else:
		var inset := face.grow(-9)
		slab(c, inset, 21, color.darkened(0.16))
		gradient(c, inset.grow(-3), 17, color.lightened(0.28), color)
		if color == PASS:
			# Лучи расходятся от звезды за билетом.
			var at := Vector2(121, 102)
			for i in 12:
				var a := TAU * i / 12.0
				var d := Vector2(99, 78)
				c.draw_colored_polygon([at, at + d * Vector2.from_angle(a),
						at + d * Vector2.from_angle(a + 0.21)], Color("fffab24a"))
	rim(c, face.grow(-5), 22, Color("ffffffbf"))


static func banner(c: Control) -> void:
	var rect := Rect2(Vector2(0, 3), c.size - Vector2(0, 6))
	slab(c, rect, 30, EDGE)
	slab(c, rect.grow(-3), 27, HEADING.darkened(0.42))
	var face := rect.grow(-3)
	face.size.y -= 5
	gradient(c, face, 25, HEADING.lightened(0.48), HEADING)
	gradient(c, face.grow(-3), 22, HEADING, HEADING.darkened(0.42))
	for side in [-1, 1]:
		var at := Vector2(c.size.x / 2.0, c.size.y / 2.0 - 2)
		sparkle(c, at + Vector2(side * (c.size.x / 2.0 - 44), 0), 11, Color("ffed88"))
		sparkle(c, at + Vector2(side * (c.size.x / 2.0 - 66), 4), 5, Color("ffc038"))


static func candy(c: Control, button: Button, color: Color, radius: int) -> void:
	var down := button.button_pressed
	var tint := color.lightened(0.08) if button.is_hovered() else color
	var rect := Rect2(Vector2.ZERO, c.size)
	var lift := 2 if down else 8
	if down:
		rect.position.y += 6
		rect.size.y -= 6
	slab(c, rect, radius, EDGE)
	slab(c, rect.grow(-3), radius - 3, tint.darkened(0.46))
	var face := rect.grow(-3)
	face.size.y -= lift
	gradient(c, face, radius - 3, tint.lightened(0.82), tint)
	var inside := face.grow(-4)
	gradient(c, inside, radius - 7, tint.lightened(0.24), tint.darkened(0.15))
	inside.size.y *= 0.52
	gradient(c, inside, radius - 7, Color("ffffff36"), Color("ffffff14"))
	rim(c, face.grow(-6), radius - 9, Color("ffffffce"))


# Отделяем объёмную подложку от надписи и области нажатия.
static func background(item: Control) -> Control:
	var layer := Control.new()
	layer.name = "Finish"
	layer.show_behind_parent = true
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer


static func raised(button: Button, color: Color, radius := 25) -> void:
	for state in ["normal", "hover", "pressed"]:
		var style := UI.surface(color, radius)
		style.draw_center = false
		style.content_margin_top = 6 if state == "pressed" else 0
		style.content_margin_bottom = 2 if state == "pressed" else 8
		button.add_theme_stylebox_override(state, style)
	var layer := background(button)
	layer.draw.connect(candy.bind(layer, button, color, radius))
	for event in [button.button_down, button.button_up, button.mouse_entered, button.mouse_exited]:
		event.connect(layer.queue_redraw)


static func typeface(node: Control, ink := EDGE, outline := 7) -> void:
	node.add_theme_font_override("font", UI.number_font())
	node.add_theme_color_override("font_outline_color", ink)
	node.add_theme_constant_override("outline_size", outline)
	node.add_theme_color_override("font_shadow_color", ink)
	node.add_theme_constant_override("shadow_offset_x", 0)
	node.add_theme_constant_override("shadow_offset_y", 2)


static func canopy(c: Control, height: float) -> void:
	gradient(c, Rect2(Vector2.ZERO, c.size), 0, Color("157ac3"), BACK)
	var stripes := maxi(5, roundi(c.size.x / 102.0))
	var w := c.size.x / stripes
	var radius := roundi(w * 0.43)
	for i in stripes:
		var color: Color = CANOPY[i % CANOPY.size()]
		var x := i * w
		var stripe := Rect2(x, -w, w + 0.5, height + w)
		slab(c, Rect2(x, -w, w + 0.5, height + w + 10), radius, Color("1213504a"))
		slab(c, stripe, radius, color.darkened(0.45))
		stripe.size.y -= 6
		gradient(c, stripe, radius, color.lightened(0.13), color.darkened(0.20))
		stripe.size.y -= 6
		gradient(c, stripe, radius, color.lightened(0.35), color)
		var bottom := height - radius - 11
		c.draw_arc(Vector2(x + w * 0.5, bottom), radius - 6, 1.95, 2.86, 16, Color("ffffff44"), 5, true)
		c.draw_rect(Rect2(x + 2, 0, w - 4, height * 0.49), Color("ffffff19"))


# Окна меню и уровня делят с витриной кромку, объём, шрифт и подсветку.
static func window(panel: Control, padding := 24) -> StyleBoxFlat:
	var style := UI.surface(Color.TRANSPARENT, 36, padding)
	panel.add_theme_stylebox_override("panel", style)
	panel.draw.connect(draw_window.bind(panel))
	return style


static func draw_window(panel: Control) -> void:
	var r := Rect2(Vector2.ZERO, panel.size)
	if minf(r.size.x, r.size.y) < 70:
		return
	slab(panel, Rect2(0, 9, r.size.x, r.size.y), 38, Color("07143366"))
	slab(panel, r, 38, EDGE)
	slab(panel, r.grow(-4), 34, Color("083979"))
	r = r.grow(-4)
	r.size.y -= 9
	gradient(panel, r, 34, Color("9fffff"), Color("009cff"))
	gradient(panel, r.grow(-5), 29, Color("049fff"), Color("0062d5"))
	gradient(panel, r.grow(-12), 23, Color("144ba2"), Color("022865"))
	gradient(panel, r.grow(-15), 20, Color("197eed"), Color("193e9e"))
	rim(panel, r.grow(-6), 27, Color("ffffffb0"))


static func well(c: Control, top := Color("003687"), bottom := Color("0d58b7")) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	if minf(r.size.x, r.size.y) < 30:
		return
	slab(c, r, 24, Color("56bcff"))
	r.size.y -= 3
	slab(c, r, 24, Color("092760"))
	gradient(c, r.grow(-4), 20, top, bottom)


static func heading(label: Label, stars := true) -> void:
	typeface(label, EDGE, 8)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if stars:
		label.draw.connect(func():
			var font := label.get_theme_font("font")
			var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1,
					label.get_theme_font_size("font_size")).x
			if label.size.x < width + 110:
				return
			for side in [-1, 1]:
				var pos := label.size * 0.5 + Vector2(side * (width * 0.5 + 32), 0)
				sparkle(label, pos, 11, Color("fff184"))
				sparkle(label, pos + Vector2(side * 15, 8), 5, GOLD))
