class_name Board
extends Node3D

# Каждый цвет рисуется одним MultiMesh. Живые блоки занимают начало его буфера,
# поэтому после попадания скрытый куб больше не отправляется на отрисовку.

const BLOCK_SIZE := Vector3(0.9, 0.6, 0.9)
const BLOCK_RADIUS := 0.14

var level: Level
var blocks := {}  # клетка -> [MultiMesh, активные клетки цвета, номер блока]


# field — сторона поля в мире: она постоянная, а блоки масштабируются, чтобы влезть в неё.
func build_level(new_level: Level, field: float) -> void:
	level = new_level
	for child in get_children():
		child.queue_free()
	blocks.clear()

	scale = Vector3.ONE * field / level.size
	# Клетка (0, 0) в левом верхнем углу, центр поля в начале координат.
	position = Vector3(-field / 2.0, 0, -field / 2.0)

	var cells_by_color := {}
	for row in level.size:
		for col in level.size:
			var color := level.get_cell(col, row)
			if color != "":
				if not cells_by_color.has(color):
					cells_by_color[color] = []
				cells_by_color[color].append(Vector2i(col, row))

	var mesh := RoundedBox.make(BLOCK_SIZE, BLOCK_RADIUS, 1)
	for color in cells_by_color:
		var cells: Array = cells_by_color[color]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.use_colors = not level.background_lighting.is_empty()
		multimesh.instance_count = cells.size()
		for i in cells.size():
			set_block_instance(multimesh, i, cells[i])
			blocks[cells[i]] = [multimesh, cells, i]
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = block_material(Level.COLORS[color])
		add_child(instance)


func block_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = not level.background_lighting.is_empty()
	# Лёгкий глянец: блики на скруглённых краях (без clearcoat — на телефонах он дорогой).
	mat.roughness = 0.25
	mat.metallic_specular = 0.4
	return mat


func set_simple_lighting(enabled: bool) -> void:
	var mode := BaseMaterial3D.SHADING_MODE_PER_VERTEX if enabled else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	for child in get_children():
		var instance := child as MultiMeshInstance3D
		if instance and not instance.is_queued_for_deletion():
			var material := instance.material_override as StandardMaterial3D
			material.shading_mode = mode


func remove_block(cell: Vector2i) -> void:
	if not blocks.has(cell):
		return
	var entry: Array = blocks[cell]
	blocks.erase(cell)
	var multimesh: MultiMesh = entry[0]
	var cells: Array = entry[1]
	var index: int = entry[2]
	var last: Vector2i = cells.pop_back()
	if index < cells.size():
		cells[index] = last
		blocks[last][2] = index
		set_block_instance(multimesh, index, last)
	multimesh.visible_instance_count = cells.size()



func set_block_instance(multimesh: MultiMesh, index: int, cell: Vector2i) -> void:
	multimesh.set_instance_transform(index, Transform3D(Basis(), cell_center(cell)))
	if multimesh.use_colors:
		var row: String = level.background_lighting[cell.y]
		var tone := 1.0 - int(row[cell.x]) * 0.071
		multimesh.set_instance_color(index, Color(tone, tone, tone))


func cell_to_world(cell: Vector2i) -> Vector3:
	return to_global(cell_center(cell))


# Середина клетки в координатах поля (как было у GridMap с клеткой 1×1×1).
func cell_center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0.5, cell.y + 0.5)
