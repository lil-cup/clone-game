class_name BoardTileSprites
extends Node2D

const TILE_SIZE := 64
const TILE_WORLD_SIZE := 1.4
const ATLAS_COLUMNS := 12

var board: Board
var camera: Camera3D
var atlas: SubViewport
var ready_to_use := false
var cells: Array[Vector2i] = []
var regions := {}
var tile_side := 0.0
var field_origin := Vector2.ZERO
var cell_step := Vector2.ZERO


func bake(source: Board, view: Camera3D, sun: DirectionalLight3D, environment: Environment) -> void:
	board = source
	camera = view
	var tiles := {}
	var colors := {}
	for child in board.get_children():
		var batch := child as MultiMeshInstance3D
		if batch and not batch.is_queued_for_deletion():
			colors[batch.multimesh] = batch.material_override.albedo_color
	for row in board.level.size:
		for col in board.level.size:
			var cell := Vector2i(col, row)
			if not board.blocks.has(cell):
				continue
			var entry: Array = board.blocks[cell]
			var batch: MultiMesh = entry[0]
			var color: Color = colors[batch]
			var tone := batch.get_instance_color(entry[2]) if batch.use_colors else Color.WHITE
			var tint := color * tone
			if not tiles.has(tint):
				var index := tiles.size()
				tiles[tint] = Vector2i(index % ATLAS_COLUMNS, index / ATLAS_COLUMNS)
			cells.append(cell)
			regions[cell] = Rect2(Vector2(tiles[tint]) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
	if tiles.is_empty():
		return

	var rows := ceili(float(tiles.size()) / ATLAS_COLUMNS)
	atlas = SubViewport.new()
	atlas.size = Vector2i(ATLAS_COLUMNS, rows) * TILE_SIZE
	atlas.own_world_3d = true
	atlas.transparent_bg = true
	atlas.msaa_3d = Viewport.MSAA_2X
	atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(atlas)
	var scene := Node3D.new()
	atlas.add_child(scene)
	var light := sun.duplicate(0) as DirectionalLight3D
	scene.add_child(light)
	light.global_transform = sun.global_transform

	var tile_camera := Camera3D.new()
	tile_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	tile_camera.size = rows * TILE_WORLD_SIZE
	tile_camera.environment = environment.duplicate()
	tile_camera.environment.background_mode = Environment.BG_CLEAR_COLOR
	tile_camera.basis = camera.global_basis.orthonormalized()
	tile_camera.position = tile_camera.basis.z * 60.0
	scene.add_child(tile_camera)
	tile_camera.make_current()

	var first: Array = board.blocks[cells[0]]
	var mesh: Mesh = first[0].mesh
	for tint: Color in tiles:
		var tile: Vector2i = tiles[tint]
		var cube := MeshInstance3D.new()
		cube.mesh = mesh
		var material := board.block_material(tint)
		material.vertex_color_use_as_albedo = false
		# При уменьшении спрайта яркий блик сливается в пятно. Смягчаем его при запекании.
		material.roughness = 0.42
		material.metallic_specular = 0.27
		cube.material_override = material
		var x := tile.x - float(ATLAS_COLUMNS - 1) * 0.5
		var y := float(rows - 1) * 0.5 - tile.y
		cube.position = (tile_camera.basis.x * x + tile_camera.basis.y * y) * TILE_WORLD_SIZE
		scene.add_child(cube)

	atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	ready_to_use = true
	scene.queue_free()


func refresh() -> void:
	var center := board.cell_to_world(Vector2i.ZERO)
	field_origin = camera.unproject_position(center)
	var diagonal := camera.unproject_position(board.cell_to_world(Vector2i.ONE))
	cell_step = diagonal - field_origin
	tile_side = cell_step.x * TILE_WORLD_SIZE
	queue_redraw()


func _draw() -> void:
	if not ready_to_use:
		return
	var texture := atlas.get_texture()
	var dimensions := Vector2.ONE * tile_side
	for cell in cells:
		if board.blocks.has(cell):
			var center := field_origin + Vector2(cell) * cell_step
			draw_texture_rect_region(texture, Rect2(center - dimensions * 0.5, dimensions), regions[cell])
