extends SubViewportContainer

const PANDA_SPRITE := preload("res://assets/panda_speed_preview.png")
const DIRECTION_COUNT := 16
const ATLAS_COLUMNS := 4
const FRAME_SIZE := 128
const PANDA_COLORS := ["S", "Y", "B", "P"]
const BLOCK_PATTERN := [
	".SS.SS.",
	"SSSSSSS",
	"SSSPSSS",
	".SPYPS.",
	"..SPS..",
	"...S...",
]

var viewport: SubViewport
var conveyor: Conveyor
var mobile_flat := OS.has_feature("web_ios") or OS.has_feature("web_android")
var track := Curve2D.new()
var pandas: Array[Shooter] = []
var distance := 0.0
var multiplier := 2


func _ready() -> void:
	custom_minimum_size = Vector2(472, 286)
	mouse_filter = MOUSE_FILTER_IGNORE
	if mobile_flat:
		make_flat_track()
		return
	viewport = SubViewport.new()
	conveyor = Conveyor.new()
	stretch = true
	stretch_shrink = 2
	viewport.size = Vector2i(236, 143)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)

	var lighting := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("20264a")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.65
	lighting.environment = environment
	viewport.add_child(lighting)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 0.9
	viewport.add_child(sun)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 23.5
	camera.rotation_degrees.x = -Game.CAMERA_TILT
	camera.position = camera.basis.z * 50 + Vector3.UP * 0.45
	viewport.add_child(camera)
	camera.make_current()

	viewport.add_child(conveyor)
	conveyor.build(Game.FIELD, BLOCK_PATTERN[0].length())
	make_blocks()

	for color in PANDA_COLORS:
		var panda := Shooter.new()
		viewport.add_child(panda)
		panda.setup(color, 12)
		panda.scale = Vector3.ONE * Game.BELT_SCALE
		pandas.append(panda)
	place_pandas()


func make_blocks() -> void:
	var mesh := RoundedBox.make(Vector3.ONE * 1.38, 0.16, 1)
	for y in BLOCK_PATTERN.size():
		for x in BLOCK_PATTERN[y].length():
			var color: String = BLOCK_PATTERN[y][x]
			if color == ".":
				continue
			var block := MeshInstance3D.new()
			block.mesh = mesh
			block.material_override = conveyor.plain_material(Level.COLORS[color])
			block.position = Vector3((x - 3.0) * 1.53, 0.7, (y - 2.5) * 1.53)
			viewport.add_child(block)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if mobile_flat:
		distance = fposmod(distance + 92.0 * multiplier * delta, track.get_baked_length())
		queue_redraw()
		return
	var travel := Game.SPEED * multiplier * delta
	distance = fposmod(distance + travel, conveyor.length)
	conveyor.scroll(travel)
	place_pandas()


func place_pandas() -> void:
	for i in pandas.size():
		var panda := pandas[i]
		var at := distance + i * conveyor.length / pandas.size()
		var inward := conveyor.inward(at)
		panda.position = conveyor.point(at)
		panda.rotation.y = atan2(-inward.x, -inward.z)



# Мобильный предпросмотр не создаёт второй мир WebGL при открытии карточки.
func make_flat_track() -> void:
	var centers := [Vector2(103, 71), Vector2(369, 71), Vector2(369, 215), Vector2(103, 215)]
	for corner in 4:
		for step in 9:
			var angle := PI + (corner + step / 8.0) * PI / 2.0
			track.add_point(centers[corner] + Vector2.from_angle(angle) * 31.0)
	track.add_point(track.get_point_position(0))


func _draw() -> void:
	if not mobile_flat or track.point_count == 0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("20264a"))
	draw_set_transform((size - Vector2(472, 286)) / 2.0)
	var points := track.get_baked_points()
	draw_polyline(points, Color("9b9fce"), 29.0, true)
	draw_polyline(points, Color("353959"), 23.0, true)
	for y in BLOCK_PATTERN.size():
		for x in BLOCK_PATTERN[y].length():
			var color: String = BLOCK_PATTERN[y][x]
			if color != ".":
				var pos := Vector2(180 + x * 16, 97 + y * 16)
				draw_rect(Rect2(pos + Vector2(0, 3), Vector2(15, 15)), Level.COLORS[color].darkened(0.35))
				draw_rect(Rect2(pos, Vector2(15, 15)), Level.COLORS[color])
	var circuit := track.get_baked_length()
	for i in PANDA_COLORS.size():
		var at_distance := fposmod(distance + i * circuit / PANDA_COLORS.size(), circuit)
		var at := track.sample_baked(at_distance)
		var forward := track.sample_baked(fposmod(at_distance + 2.0, circuit))
		forward -= track.sample_baked(fposmod(at_distance - 2.0, circuit))
		var inward := Vector2(-forward.y, forward.x)
		var index := posmod(roundi(inward.angle() * DIRECTION_COUNT / TAU), DIRECTION_COUNT)
		var region := Rect2(Vector2(index % ATLAS_COLUMNS, index / ATLAS_COLUMNS) * FRAME_SIZE,
			Vector2.ONE * FRAME_SIZE)
		var box := Rect2(at - Vector2(18, 18), Vector2(36, 36))
		draw_texture_rect_region(PANDA_SPRITE, box, region, Level.COLORS[PANDA_COLORS[i]])
