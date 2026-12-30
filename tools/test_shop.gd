extends SceneTree

var shop


func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func settle(frames := 12) -> void:
	for i in frames:
		await process_frame


func reload_profile() -> void:
	var saved := Progress.test_config.encode_to_text()
	Progress.test_config = ConfigFile.new()
	assert(Progress.test_config.parse(saved) == OK)


func life_packs() -> void:
	assert(Progress.LIFE_PACKS == {1:500, 5:2000, 10:3500})
	assert(not Progress.buy_lives(-1) and not Progress.buy_lives(2))
	for count in [1, 5, 10]:
		for start in [0, 3, 5, 11]:
			var price: int = Progress.LIFE_PACKS[count]
			Progress.test_config = ConfigFile.new()
			Progress.write("lives_lost", maxi(0, 5 - start))
			Progress.write("extra_lives", maxi(0, start - 5))
			Progress.write("lives_since", Progress.now() - 3000)
			Progress.write("coins", price - 1)
			assert(not Progress.buy_lives(count))
			assert(Progress.coins() == price - 1 and Progress.lives() == start)
			Progress.write("coins", price)
			assert(Progress.buy_lives(count))
			reload_profile()
			var total: int = start + count
			assert(Progress.lives() == total and Progress.coins() == 0)
			if total < 5:
				assert(abs(Progress.next_life_in() - 83400) < 3)
			Progress.write("lives_since", Progress.now() - Progress.LIFE_SECONDS * 12)
			assert(Progress.lives() == maxi(5, total))
			assert(Progress.next_life_in() == 0)
			while total > 5:
				Progress.lose_life(1)
				total -= 1
				assert(Progress.lives() == total and Progress.next_life_in() == 0)
			Progress.lose_life(1)
			assert(Progress.lives() == 4 and abs(Progress.next_life_in() - 86400) < 3)
	print("PASS полные пакеты, нехватка одной монеты, сохранение, расход запаса и восстановление до пяти")


func button(id: String) -> Button:
	var b := shop.find_child(id, true, false) as Button
	assert(b and not b.disabled)
	return b


func reveal(b: Button) -> void:
	shop.scroll.scroll_vertical += roundi(b.global_position.y - shop.scroll.global_position.y - 340)
	await settle()
	assert(shop.scroll.get_global_rect().encloses(b.get_global_rect()), str(b.name))


func tap(b: Button) -> void:
	await reveal(b)
	var pos := b.get_global_rect().get_center()
	for state in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.pressed = state
		root.push_input(event, true)
		await process_frame


func swipe(button: Button) -> void:
	var previous := Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	var pos := button.get_global_rect().get_center()
	for i in 12:
		var event: InputEventMouse
		if i == 0 or i == 11:
			var touch := InputEventMouseButton.new()
			touch.button_index = MOUSE_BUTTON_LEFT
			touch.pressed = i == 0
			event = touch
		else:
			var drag := InputEventMouseMotion.new()
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
			drag.relative = Vector2(0, -18)
			pos += drag.relative
			event = drag
		event.position = pos
		root.push_input(event, true)
		await process_frame
	Input.emulate_touch_from_mouse = previous


func check_art() -> void:
	var ticket_count := 0
	var benefits: HBoxContainer = shop.feed.find_child("PassBenefits", true, false)
	var captions := ["х2 награды за уровни", "Бустер скорости", "По 5 шт. каждого бустера."]
	assert(benefits.get_child_count() == captions.size())
	for i in captions.size():
		var stack := benefits.get_child(i).get_child(0)
		var art := stack.get_child(0)
		var info := stack.get_child(1) as Label
		assert(info.text.replace("\n", " ") == captions[i])
		assert(info.get_minimum_size().x <= info.size.x)
		if i == 0:
			assert(art.get_child(0) is CoinIcon)
		elif i == 1:
			assert(art.get_child(0).texture == UI.SPEED_ICON)
		else:
			assert(art.draw.has_connections())
	var coins: Array[Node] = shop.feed.find_children("Reward_coins", "Control", true, false)
	var hearts: Array[Node] = shop.feed.find_children("Reward_heart", "Control", true, false)
	assert(coins.size() == shop.BUNDLES.size() and hearts.size() == coins.size())
	for cell in coins:
		assert(cell.get_child_count() == 1 and cell.get_child(0) is CoinIcon)
	for cell in hearts:
		assert(cell.get_child_count() == 0 and cell.draw.has_connections())
	var regions := []
	for icon in shop.feed.find_children("*", "TextureRect", true, false):
		assert(icon.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		assert(icon.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
		assert(icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		if icon.texture is AtlasTexture:
			var tile := icon.texture as AtlasTexture
			assert(tile.filter_clip and tile.region.has_area())
			assert(Rect2(Vector2.ZERO, tile.atlas.get_size()).encloses(tile.region))
			assert(icon.get_parent().get_parent() is PanelContainer)
			for other in regions:
				assert(not tile.region.intersects(other))
			regions.append(tile.region)
		elif icon.texture != UI.SPEED_ICON:
			assert(icon.texture.resource_path == "res://assets/panda_pass.png")
			ticket_count += 1
	assert(ticket_count == 1 and regions.size() == 9)


func run() -> void:
	life_packs()
	Progress.test_config = ConfigFile.new()
	Progress.write("coins", 6000)
	Progress.write("campaign_completed", 14)
	Progress.write("crystals", 10)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	await settle()
	current_scene.show_shop()
	await scene_changed
	await settle()
	shop = current_scene
	check_art()
	var rubles := {"PandaPass":499, "Coins1000":49, "Coins5000":199, "Coins10000":349,
		"Coins25000":699, "Coins50000":1199, "Coins100000":1999,
		"Bundle2000":199, "Bundle10000":399, "Bundle25000":899}
	assert(shop.BUNDLES.map(func(p): return [p.coins, p.boosters, p.lives]) ==
			[[2000,1,2], [10000,2,5], [25000,5,15]])
	var headings := []
	for node in shop.feed.get_children():
		if node is Label:
			headings.append(node.text)
	assert(headings == ["Пакеты монет", "Жизни", "Наборы"])
	for viewport in [Vector2i(1280,720), Vector2i(390,844), Vector2i(320,568), Vector2i(405,820)]:
		root.size = viewport
		await settle()
		assert(root.get_visible_rect().encloses(shop.header.get_global_rect()))
		var rect: Rect2 = shop.header.get_global_rect()
		var close_rect := button("Close").get_global_rect()
		assert(absf(close_rect.end.x - shop.size.x + 16) < 1 and close_rect.position.y < 24)
		assert(not rect.intersects(close_rect))
		assert(not shop.find_child("BackButton", true, false))
		assert(shop.scroll.get_h_scroll_bar().max_value <= shop.scroll.size.x)
		assert(shop.feed.get_global_rect().end.x + 10 <= shop.scroll.get_v_scroll_bar().global_position.x)
		shop.scroll.scroll_vertical = 9999
		await settle()
		assert(shop.scroll.get_global_rect().encloses(button("Bundle25000").get_global_rect()))
		assert(shop.header.get_global_rect() == rect and button("Close").get_global_rect() == close_rect)
		shop.scroll.scroll_vertical = 0
		await settle()
		assert(shop.scroll.get_global_rect().encloses(button("PandaPass").get_global_rect()))
	var saved := Progress.test_config.encode_to_text()
	for id in rubles:
		var b := button(id)
		assert(b.text.ends_with(" ₽") and int(b.text.replace(" ","").trim_suffix(" ₽")) == rubles[id])
		var hooks := b.pressed.get_connections()
		assert(hooks.size() == 1 and hooks[0].callable.get_method() == &"ruble_click")
		await tap(b)
		assert(saved == Progress.test_config.encode_to_text() and current_scene == shop)
	print("PASS 10 рублёвых макетов, цены, состав, порядок и прокрутка на четырёх размерах")
	await reveal(button("Lives10"))
	var prev: int = shop.scroll.scroll_vertical
	await swipe(button("Lives10"))
	await settle(50)
	assert(shop.scroll.scroll_vertical > prev and Progress.coins() == 6000)
	for amount in [10, 5, 1]:
		var b := button("Lives%d" % amount)
		var count := Progress.lives()
		var balance := Progress.coins()
		await tap(b)
		b.pressed.emit()
		assert(Progress.coins() == balance - Progress.LIFE_PACKS[amount])
		assert(Progress.lives() == count + amount)
		assert(shop.lives.text == str(Progress.lives()) and shop.coins.text == shop.number(Progress.coins()))
		await settle(40)
	assert(Progress.coins() == 0 and Progress.lives() == 21)
	await tap(button("Lives1"))
	assert(Progress.coins() == 0 and Progress.lives() == 21 and shop.notice.text == "Не хватает монет")
	button("Close").pressed.emit()
	await scene_changed
	await settle()
	assert(current_scene.lives_shown == 21 and current_scene.coins_label.text == "0")
	print("PASS покупка по касанию, защита от свайпа и двойного нажатия, обновлённый баланс в меню")
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 32:
		OS.delay_msec(15)
		await process_frame
	quit()
