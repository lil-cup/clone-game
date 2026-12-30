extends Control

# Рисунки витрины в координатах 180 × 132. Монеты, сердца и бустеры
# используют те же элементы, что счётчики и кнопки в раунде.
const INK := Color("352343")
const GOLD := Color("ffc13c")
const LIGHT := Color("fff0a0")
const SHADE := Color("d97615")


static func make(icon: String, tier := 0) -> Control:
	var art := Control.new()
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.custom_minimum_size = Vector2(180, 132)
	art.size_flags_horizontal = SIZE_SHRINK_CENTER
	if icon == "pass":
		art.draw.connect(ticket.bind(art))
	elif icon == "lives":
		art.draw.connect(hearts.bind(art, tier))
	else:
		art.draw.connect(treasure.bind(art, tier))
		var coins := [
			[[57, 91, 56], [103, 65, 72]],
			[[124, 86, 56]],
			[[60, 53, 49], [99, 43, 55], [137, 96, 46]],
			[[50, 93, 52], [135, 101, 42]],
			[[105, 78, 64], [142, 106, 38]],
			[[41, 98, 49], [90, 83, 68], [139, 98, 49]]
		]
		for spec in coins[tier]:
			var coin := CoinIcon.make(spec[2])
			coin.position = Vector2(spec[0], spec[1]) - coin.size / 2.0
			art.add_child(coin)
	return art


static func box(c: Control, rect: Rect2, radius: int, color: Color, stroke := 0) -> void:
	var shape := UI.surface(color, radius)
	shape.set_border_width_all(stroke)
	shape.border_color = INK
	c.draw_style_box(shape, rect)


static func oval(c: Control, at: Vector2, radii: Vector2, color: Color, angle := 0.0) -> void:
	c.draw_set_transform(at, angle, radii)
	c.draw_circle(Vector2.ZERO, 1, color, true, -1, true)
	c.draw_set_transform(Vector2.ZERO)


static func polygon(c: Control, points: PackedVector2Array, color: Color) -> void:
	UI.smooth_polygon(c, points, INK, 8)
	UI.smooth_polygon(c, points, color, 1.5)


static func ticket(c: Control) -> void:
	c.draw_set_transform(Vector2(90, 67), -0.15)
	box(c, Rect2(-80, -46, 160, 105), 20, SHADE, 5)
	box(c, Rect2(-80, -52, 160, 103), 20, LIGHT, 5)
	box(c, Rect2(-69, -41, 138, 81), 13, GOLD)
	for x in [-78, 78]:
		c.draw_circle(Vector2(x, 0), 13, INK, true, -1, true)
		c.draw_circle(Vector2(x + signi(x) * 4, 0), 12, Color("ffcf61"), true, -1, true)
	c.draw_set_transform(Vector2.ZERO)
	for side in [-1, 1]:
		c.draw_circle(Vector2(90 + side * 33, 39), 19, INK, true, -1, true)
	oval(c, Vector2(90, 68), Vector2(50, 43), INK)
	oval(c, Vector2(90, 67), Vector2(45, 38), Color("fffdf5"))
	for side in [-1, 1]:
		oval(c, Vector2(90 + side * 20, 66), Vector2(12, 16), INK, -side * 0.5)
		c.draw_circle(Vector2(88 + side * 19, 62), 4, Color.WHITE, true, -1, true)
	oval(c, Vector2(90, 78), Vector2(7, 5), INK)
	c.draw_arc(Vector2(90, 77), 12, 0.6, PI - 0.6, 12, INK, 3.5, true)


static func hearts(c: Control, tier: int) -> void:
	if tier >= 1:
		UI.draw_heart(c, Vector2(48, 61), 64)
		UI.draw_heart(c, Vector2(132, 61), 64)
	if tier == 2:
		UI.draw_heart(c, Vector2(90, 36), 57)
	UI.draw_heart(c, Vector2(90, 64 if tier == 0 else 79), 102 if tier == 0 else 86)


static func stack(c: Control, x: int, y: int, count: int) -> void:
	for i in count:
		var at := Vector2(x, y - 12 * i)
		box(c, Rect2(at - Vector2(30, 11), Vector2(60, 24)), 12, SHADE, 3)
		oval(c, at + Vector2.UP * 5, Vector2(27, 8), LIGHT)
		oval(c, at + Vector2.UP * 5, Vector2(21, 5), GOLD)


static func treasure(c: Control, tier: int) -> void:
	match tier:
		0:
			stack(c, 122, 102, 2)
		1:
			stack(c, 102, 94, 5)
			stack(c, 55, 107, 3)
		2:
			# Корзинка с бамбуковой ручкой.
			c.draw_arc(Vector2(84, 55), 44, PI, TAU, 30, INK, 16, true)
			c.draw_arc(Vector2(84, 55), 44, PI, TAU, 30, Color("72b854"), 9, true)
			polygon(c, [Vector2(22, 53), Vector2(144, 53), Vector2(128, 111), Vector2(38, 111)], Color("39967b"))
			box(c, Rect2(17, 49, 132, 23), 11, Color("98d95b"), 4)
			c.draw_line(Vector2(40, 92), Vector2(122, 92), Color("78ce8d"), 8)
		3:
			box(c, Rect2(26, 13, 128, 70), 22, Color("ac5333"), 5)
			box(c, Rect2(36, 24, 108, 46), 13, Color("622f34"), 3)
			stack(c, 65, 64, 2)
			stack(c, 112, 64, 3)
			box(c, Rect2(23, 60, 134, 54), 11, Color("ed8344"), 5)
			box(c, Rect2(19, 60, 142, 16), 6, GOLD, 4)
			box(c, Rect2(75, 65, 30, 30), 8, LIGHT, 4)
			c.draw_circle(Vector2(90, 79), 5, INK, true, -1, true)
		4:
			box(c, Rect2(42, 10, 112, 103), 16, Color("8792d7"), 5)
			box(c, Rect2(54, 22, 87, 79), 10, Color("382c70"), 4)
			stack(c, 106, 75, 4)
			box(c, Rect2(13, 24, 64, 94), 11, Color("bacafc"), 5)
			c.draw_circle(Vector2(44, 69), 19, INK, true, -1, true)
			c.draw_circle(Vector2(44, 69), 13, Color("7774c8"), true, -1, true)
			c.draw_circle(Vector2(44, 69), 6, Color("eff6ff"), true, -1, true)
		5:
			stack(c, 55, 87, 4)
			stack(c, 125, 87, 4)
			polygon(c, [Vector2(38, 22), Vector2(70, 37), Vector2(90, 7), Vector2(110, 37),
					Vector2(142, 22), Vector2(130, 73), Vector2(50, 73)], GOLD)
			box(c, Rect2(44, 56, 92, 20), 8, SHADE, 4)
			UI.draw_crystal(c, Vector2(90, 40), 30)
