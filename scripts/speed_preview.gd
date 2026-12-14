extends SubViewportContainer

const PANDA_COLORS := ["S", "Y", "B", "P"]
const BLOCK_PATTERN := [
	".SS.SS.",
	"SSSSSSS",
	"SSSPSSS",
	".SPYPS.",
	"..SPS..",
	"...S...",
]

var viewport := SubViewport.new()
var conveyor := Conveyor.new()
var pandas: Array[Shooter] = []
var distance := 0.0
var multiplier := 2


func _ready() -> void:
	custom_minimum_size = Vector2(472, 286)
	mouse_filter = MOUSE_FILTER_IGNORE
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
	camera.size = 30.0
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
	var travel := Game.SPEED * multiplier * delta
	distance = fposmod(distance + travel, conveyor.length)
	conveyor.scroll(travel)
	place_pandas()


func place_pandas() -> void:
	for i in pandas.size():
		var panda := pandas[i]
		var at := distance + i * conveyor.length / pandas.size()
		var inward := conveyor.inward(at)
		panda.position = conveyor.rider_position(at)
		panda.rotation.y = atan2(-inward.x, -inward.z)

	conveyor.show_platforms(pandas, Game.MAX_ON_BELT)
