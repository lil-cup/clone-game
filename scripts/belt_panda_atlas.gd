class_name BeltPandaAtlas
extends SubViewport

const FRAME_SIZE := 96
const ANGLES := 32
const WORLD_SIZE := 2.8
const CENTER := Vector3(0, 0.65, 0)

var color_rows := {}
var ready_to_use := false
var bake_scene := Node3D.new()


func bake(shooters: Array, source_camera: Camera3D, sun: DirectionalLight3D, environment: Environment) -> void:
	for shooter: Shooter in shooters:
		if not color_rows.has(shooter.color):
			color_rows[shooter.color] = color_rows.size()
	if color_rows.is_empty():
		return

	size = Vector2i(ANGLES, color_rows.size()) * FRAME_SIZE
	own_world_3d = true
	transparent_bg = true
	msaa_3d = SubViewport.MSAA_2X
	add_child(bake_scene)
	var cache_sun := sun.duplicate(0) as DirectionalLight3D
	bake_scene.add_child(cache_sun)
	cache_sun.global_transform = sun.global_transform

	var camera := Camera3D.new()
	camera.environment = environment.duplicate()
	camera.environment.background_mode = Environment.BG_CLEAR_COLOR
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = color_rows.size() * WORLD_SIZE
	camera.basis = source_camera.global_basis.orthonormalized()
	camera.position = CENTER + camera.basis.z * 60.0
	bake_scene.add_child(camera)
	camera.make_current()

	for color: String in color_rows:
		var material := Shooter.material_for(Level.COLORS[color])
		var y := (float(color_rows.size() - 1) * 0.5 - int(color_rows[color])) * WORLD_SIZE
		for angle in ANGLES:
			var panda := Shooter.MODEL.instantiate() as Node3D
			bake_scene.add_child(panda)
			var x := (angle - float(ANGLES - 1) * 0.5) * WORLD_SIZE
			panda.position = camera.basis.x * x + camera.basis.y * y
			panda.rotation.y = TAU * angle / ANGLES
			var mesh := panda.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
			mesh.material_override = material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	render_target_update_mode = UPDATE_ONCE
	await RenderingServer.frame_post_draw
	ready_to_use = true
	# Сохраняем только текстуру, геометрия после первого кадра больше не нужна.
	bake_scene.queue_free()


func region_for(color: String, rotation_y: float) -> Rect2:
	var frame := posmod(roundi(rotation_y * ANGLES / TAU), ANGLES)
	return Rect2(Vector2(frame, color_rows[color]) * FRAME_SIZE, Vector2.ONE * FRAME_SIZE)
