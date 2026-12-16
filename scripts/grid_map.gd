class_name Board
extends Node3D

# Поле из блоков. Все блоки одного цвета — один MultiMesh: рисуются одним вызовом,
# а сбитый блок просто сжимается в ноль. Раньше поле было GridMap, и он при каждом
# удалении пересобирал меш целого куска поля — когда стреляли несколько пушек сразу,
# игра подлагивала (особенно в браузере).

const BLOCK_SIZE := Vector3(0.9, 0.6, 0.9)
const BLOCK_RADIUS := 0.14

var cover_cells: Dictionary[Vector2i, int] = {}
var cover_mesh: MultiMesh
var level: Level
var blocks := {}  # клетка -> [MultiMesh, номер блока в нём]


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
		multimesh.use_colors = true
		multimesh.instance_count = cells.size()
		for i in cells.size():
			multimesh.set_instance_transform(i, Transform3D(Basis(), cell_center(cells[i])))
			multimesh.set_instance_color(i, block_tint(cells[i], color))
			blocks[cells[i]] = [multimesh, i]
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.set_meta("base_color", Level.COLORS[color])
		instance.material_override = block_material(Level.COLORS[color])
		add_child(instance)
	build_covers()


# Один общий слой с белыми отметками защиты. На обычных картах ничего не создаём.
func build_covers() -> void:
	cover_cells.clear()
	cover_mesh = null
	if level.covers.is_empty():
		return
	cover_mesh = MultiMesh.new()
	cover_mesh.transform_format = MultiMesh.TRANSFORM_3D
	cover_mesh.mesh = RoundedBox.make(Vector3(0.58, 0.1, 0.18), 0.045, 1)
	cover_mesh.instance_count = level.covers.size()
	for cell in level.covers:
		var index := cover_cells.size()
		cover_cells[cell] = index
		cover_mesh.set_instance_transform(index, Transform3D(Basis(), cell_center(cell) + Vector3.UP * 0.34))
	var layer := MultiMeshInstance3D.new()
	layer.multimesh = cover_mesh
	layer.set_meta("base_color", Level.COLORS.W)
	layer.material_override = block_material(Level.COLORS.W)
	add_child(layer)


func remove_cover(cell: Vector2i) -> void:
	if cover_cells.has(cell):
		cover_mesh.set_instance_transform(cover_cells[cell], Transform3D(Basis.from_scale(Vector3.ZERO), cell_center(cell)))
		cover_cells.erase(cell)


# Свет сверху слева. Границы цветовых пятен подчёркиваем один раз при сборке поля.
func block_tint(cell: Vector2i, key: String) -> Color:
	# На широких участках мягко меняем тон от освещённого угла к противоположному.
	var diagonal := cell.x + cell.y - (level.size - 1)
	var light := -signi(diagonal) if absi(diagonal) > level.size * 0.32 else 0
	for direction in [Vector2i.UP, Vector2i.LEFT]:
		light += int(same_color(cell - direction, key)) - int(same_color(cell + direction, key))
	light = clampi(light, -2, 2)
	var base: Color = Level.COLORS[key]
	if light > 0:
		return base.lightened(0.085 * light)
	return base.darkened(-0.055 * light)


func same_color(cell: Vector2i, key: String) -> bool:
	return Rect2i(0, 0, level.size, level.size).has_point(cell) and level.get_cell(cell.x, cell.y) == key


# Сравнение без пересборки поля, даже когда блоки уже в процессе удаления.
func toggle_shading() -> void:
	level.shaded_blocks = not level.shaded_blocks
	for batch in get_children():
		if not batch.is_queued_for_deletion():
			batch.material_override = block_material(batch.get_meta("base_color"))


func block_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if level.shaded_blocks:
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
	else:
		mat.albedo_color = color
	# Лёгкий глянец: блики на скруглённых краях (без clearcoat — на телефонах он дорогой).
	mat.roughness = 0.25
	mat.metallic_specular = 0.4
	return mat


func remove_block(cell: Vector2i) -> void:
	if not blocks.has(cell):
		return
	var entry: Array = blocks[cell]
	blocks.erase(cell)
	var multimesh: MultiMesh = entry[0]
	multimesh.set_instance_transform(entry[1], Transform3D(Basis.from_scale(Vector3.ZERO), cell_center(cell)))


func cell_to_world(cell: Vector2i) -> Vector3:
	return to_global(cell_center(cell))


# Середина клетки в координатах поля (как было у GridMap с клеткой 1×1×1).
func cell_center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0.5, cell.y + 0.5)
