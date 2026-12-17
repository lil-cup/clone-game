extends RefCounted

# Контуры строим в большом разрешении один раз для всех уровней.
static var textures := {}


static func make(id: String, lock: bool, width: float) -> Sprite3D:
	var token := id + str(lock)
	if not textures.has(token):
		textures[token] = draw_gold(lock, Color("ffbf24") if id == "Y" else Level.COLORS[id])
	var sprite := Sprite3D.new()
	sprite.texture = textures[token]
	sprite.pixel_size = width / sprite.texture.get_width()
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.no_depth_test = true
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sprite


static func rounded(p: Vector2, half: Vector2, radius: float) -> float:
	var d := p.abs() - half + Vector2.ONE * radius
	return d.max(Vector2.ZERO).length() + minf(maxf(d.x, d.y), 0.0) - radius


static func draw_gold(lock: bool, gold: Color) -> Texture2D:
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var p := Vector2(x - 64, y - 64)
			var dist: float
			var hole := false
			if lock:
				var arch := Vector2(p.x, minf(p.y + 22, 0.0))
				var shackle := maxf(absf(arch.length() - 26.0) - 8.0, p.y)
				var base := rounded(p - Vector2(0, 17), Vector2(48, 36), 23)
				dist = minf(shackle, base)
				hole = p.distance_to(Vector2(0, 10)) < 12.0 or (p.y > 10 and p.y < 37 and absf(p.x) < p.y * 0.27 + 3)
			else:
				var ring := absf(p.distance_to(Vector2(0, -24)) - 23.0) - 10.0
				var stem := rounded(p - Vector2(0, 27), Vector2(10, 28), 5)
				var tooth := rounded(p - Vector2(14, 43), Vector2(15, 9), 4)
				dist = minf(ring, minf(stem, tooth))
			if dist > 5.0:
				continue
			var shade := gold.lerp(Color("fff5a2"), clampf(0.52 - p.y / 95.0 - p.x / 160.0, 0, 1))
			if dist > -5:
				shade = gold.darkened(0.22) if p.y > 0 else gold.lightened(0.65)
			if dist >= 0 or hole:
				shade = Color("412438")
			shade.a = clampf(5.0 - dist, 0, 1)
			image.set_pixel(x, y, shade)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
