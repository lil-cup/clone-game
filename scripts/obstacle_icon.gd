extends RefCounted

# Контрастная окантовка остаётся читаемой даже на белых клетках.
const KEY := [
	"..........###..",
	".........#+++#.",
	"........#+...+#",
	"........#+...+#",
	"........#+...+#",
	".........#+++#.",
	".......###OO#..",
	"......##O......",
	".....##O.......",
	"....##O........",
	"...##O##.......",
	"..##O.OO.......",
	".##O...........",
	"..O##..........",
	"...OO..........",
]
const LOCK := [
	".....#####.....",
	"....#+++++#....",
	"...#+.....+#...",
	"...#+.....+#...",
	"...#+.....+#...",
	"..###########..",
	".#+++++++++++#.",
	".#+####.####+#.",
	".#####...#####.",
	".#####...#####.",
	".######.######.",
	".######.######.",
	".#OOOOOOOOOOO#.",
	"..OOOOOOOOOOO..",
	"...............",
]

static var textures := {}


static func make(id: String, lock: bool, width: float) -> Sprite3D:
	var token := id + str(lock)
	if not textures.has(token):
		textures[token] = draw_icon(LOCK if lock else KEY, Level.COLORS[id])
	var sprite := Sprite3D.new()
	sprite.texture = textures[token]
	sprite.pixel_size = width / sprite.texture.get_width()
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.no_depth_test = true
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sprite


static func draw_icon(rows: Array, color: Color) -> Texture2D:
	var image := Image.create(17, 17, false, Image.FORMAT_RGBA8)
	var tones := {"#":color, "+":color.lightened(0.65), "O":color.darkened(0.3)}
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != ".":
				image.fill_rect(Rect2i(x, y, 3, 3), Level.COLORS.N.darkened(0.6))
	for y in rows.size():
		for x in rows[y].length():
			var pixel: String = rows[y][x]
			if pixel != ".":
				image.set_pixel(x+1, y+1, tones[pixel])
	return ImageTexture.create_from_image(image)
