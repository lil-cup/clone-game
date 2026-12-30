extends RefCounted

const TICKET := preload("res://assets/panda_pass.png")
const REWARDS := preload("res://assets/shop_rewards.png")
# Области с прозрачными полями. В исходнике предметы разного размера.
const COINS := [
	Rect2(22, 68, 364, 326), Rect2(433, 38, 370, 364), Rect2(854, 33, 387, 368),
	Rect2(26, 427, 371, 405), Rect2(401, 457, 404, 371), Rect2(822, 406, 419, 429),
]
const LIVES := [
	Rect2(18, 886, 366, 326), Rect2(394, 879, 422, 332), Rect2(831, 888, 427, 323),
]


static func make(icon: String, tier := 0) -> TextureRect:
	var art := TextureRect.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if icon == "pass":
		art.texture = TICKET
		art.custom_minimum_size = Vector2(214, 146)
	else:
		var tile := AtlasTexture.new()
		tile.atlas = REWARDS
		tile.region = (COINS if icon == "coins" else LIVES)[tier]
		tile.filter_clip = true
		art.texture = tile
		art.custom_minimum_size = Vector2(180, 142)
	return art
