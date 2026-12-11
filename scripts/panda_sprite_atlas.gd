class_name PandaSpriteAtlas
extends SubViewport

const FRAME_SIZE := 64
const ANGLES := 32
const WORLD_SIZE := 2.8
const CENTER := Vector3(0, 0.65, 0)

var color_rows := {}
var ready_to_use := false


func bake(shooters: Array, source_camera: Camera3D, sun: DirectionalLight3D, environment: Environment) -> void:
	if shooters.is_empty():
		return
	for shooter: Shooter in shooters:
		var tint: Color = Level.COLORS[shooter.color]
		if not color_rows.has(tint):
			color_rows[tint] = color_rows.size() * 2
	color_rows[Shooter.MYSTERY] = color_rows.size() * 2

	var rows := color_rows.size() * 2
	size = Vector2i(ANGLES, rows) * FRAME_SIZE
	own_world_3d = true
	transparent_bg = true
	msaa_3d = SubViewport.MSAA_2X
	var bake_scene := Node3D.new()
	add_child(bake_scene)
	var cache_sun := sun.duplicate(0) as DirectionalLight3D
	bake_scene.add_child(cache_sun)
	cache_sun.global_transform = sun.global_transform

	var camera := Camera3D.new()
	camera.environment = environment.duplicate()
	camera.environment.background_mode = Environment.BG_CLEAR_COLOR
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = rows * WORLD_SIZE
	camera.basis = source_camera.global_basis.orthonormalized()
	camera.position = CENTER + camera.basis.z * 60.0
	bake_scene.add_child(camera)
	camera.make_current()

	var example: Shooter = shooters[0]
	var mesh_transform := example.visual.global_transform.affine_inverse() * example.body.global_transform
	for tint: Color in color_rows:
		var poses := MultiMesh.new()
		poses.transform_format = MultiMesh.TRANSFORM_3D
		poses.mesh = example.body.mesh
		poses.instance_count = ANGLES * 2
		for pose in 2:
			var row := int(color_rows[tint]) + pose
			var y := (float(rows - 1) * 0.5 - row) * WORLD_SIZE
			for angle in ANGLES:
				var x := (angle - float(ANGLES - 1) * 0.5) * WORLD_SIZE
				var origin := camera.basis.x * x + camera.basis.y * y
				var turn := Basis(Vector3.UP, TAU * angle / ANGLES)
				var lean := Basis(Vector3.RIGHT, Shooter.LEAN * pose)
				poses.set_instance_transform(pose * ANGLES + angle, Transform3D(turn * lean, origin) * mesh_transform)
		var view := MultiMeshInstance3D.new()
		view.multimesh = poses
		view.material_override = Shooter.material_for(tint)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bake_scene.add_child(view)

	render_target_update_mode = UPDATE_ONCE
	await RenderingServer.frame_post_draw
	ready_to_use = true
	# Сохраняем только текстуру, геометрия после первого кадра больше не нужна.
	bake_scene.queue_free()


func region_for(tint: Color, rotation_y: float, lean: float) -> Rect2:
	var frame := posmod(roundi(rotation_y * ANGLES / TAU), ANGLES)
	var row := int(color_rows[tint]) + int(lean >= Shooter.LEAN * 0.5)
	return Rect2(Vector2(frame, row) * FRAME_SIZE, Vector2.ONE * FRAME_SIZE)
