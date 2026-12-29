extends RefCounted

# Время вылета и посадки одинаково для сцены и покадровой проверки.
# Без Board ведём только состояние, не создавая графику.
const INTERVAL := 0.20
const MOUTH_OFFSET := Vector3(0, 3.78, -1.025)

class Flight:
	var cell: Vector2i
	var cube: MeshInstance3D
	var target: Vector3
	var height: float
	var duration: float
	var age := 0.0

var field: Level
var view: Board
var stock := Level.PIPE_CAPACITY
var model: Node3D
var counter: Label3D
var batch: MultiMesh
var mesh: BoxMesh
var material: StandardMaterial3D
var mouth: Vector3
var flights: Array[Flight] = []
var pending: Dictionary[Vector2i, bool] = {}
var snapshot: Array[String]
var reserved := {}
var delay := 0.0
var dirty := false
var opened := false


func _init(level: Level, grid: Board = null) -> void:
	field = level
	view = grid
	snapshot = level.cells.duplicate()
	var center := level.pipe_area.get_center()
	var origin := Vector3(center.x, 0, center.y)
	mouth = origin + MOUTH_OFFSET
	if view:
		batch = view.blocks[level.pipe_targets.front()][0]
		mesh = BoxMesh.new()
		material = StandardMaterial3D.new()
		material.albedo_color = Level.COLORS[level.pipe_key]
		build_model(origin)
	opened = field.block_pipe_open(snapshot)


func build_model(origin: Vector3) -> void:
	model = load("res://models/block_pipe.glb").instantiate()
	model.name = "BlockPipe"
	model.position = origin
	view.add_child(model)
	# На №102 оставляем исходный материал. На других картах переносим
	# светотень модели на цвет восстанавливаемых кубиков.
	if field.pipe_key != "D":
		var base: Color = Level.COLORS[field.pipe_key]
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var surface := part.get_active_material(0) as StandardMaterial3D
			if surface:
				var tint := surface.duplicate() as StandardMaterial3D
				var shade := surface.albedo_color.v
				tint.albedo_color = base.darkened(1.0 - shade / 0.67) if shade < 0.67 else base.lightened((shade - 0.67) * 1.6)
				part.material_override = tint
	counter = Label3D.new()
	counter.name = "Stock"
	counter.rotation.x = -PI / 2
	counter.position = Vector3(0, 1.84, 1.54)
	counter.font = preload("res://fonts/nunito_ui.tres")
	counter.font_size = 100
	counter.pixel_size = 0.019
	counter.outline_size = 21
	counter.outline_modulate = Color("14213a")
	counter.double_sided = false
	counter.text = str(stock)
	model.add_child(counter)


# Снаряд освобождает место по прибытии. Сохраняем даже те пустоты,
# которые появились до первого просвета к трубе.
func impact(cell: Vector2i) -> void:
	if stock == 0:
		return
	snapshot[cell.y * field.size + cell.x] = ""
	dirty = true


func commit() -> void:
	if not dirty:
		return
	dirty = false
	for cell in field.pipe_targets:
		if snapshot[cell.y * field.size + cell.x] == "" and not reserved.has(cell):
			pending[cell] = true
	opened = field.block_pipe_open(snapshot)
	try_launch()


func try_launch() -> void:
	if stock == 0 or not opened or delay > 0.0 or pending.is_empty():
		return
	var flight := Flight.new()
	flight.cell = pending.keys().front()
	pending.erase(flight.cell)
	reserved[flight.cell] = true
	flight.target = Vector3(flight.cell.x + 0.5, 0.5, flight.cell.y + 0.5)
	var distance := mouth.distance_to(flight.target)
	flight.duration = clampf(0.34 + 0.014 * distance, 0.40, 0.72)
	flight.height = 2.4 + distance * 0.14
	flights.append(flight)
	delay = INTERVAL
	stock -= 1
	if view:
		flight.cube = MeshInstance3D.new()
		flight.cube.mesh = mesh
		flight.cube.material_override = material
		flight.cube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flight.cube.position = mouth
		view.add_child(flight.cube)
		counter.text = str(stock)
		model.visible = stock > 0
	if stock == 0:
		pending.clear()
		field.clear_pipe_area()


func land(flight: Flight) -> void:
	var cell := flight.cell
	reserved.erase(cell)
	snapshot[cell.y * field.size + cell.x] = field.pipe_key
	field.restore_pipe_block(cell)
	if view:
		flight.cube.hide()
		flight.cube.queue_free()
		view.restore_block(cell, batch, field.pipe_key)
	opened = field.block_pipe_open(snapshot)
	try_launch()


# Длинный кадр делим по моментам вылета, чтобы не склеивать кубики.
func advance(delta: float) -> void:
	while delta > 0.0 and (delay > 0.0 or not flights.is_empty()):
		var step := minf(delta, delay) if delay > 0.0 else delta
		delta -= step
		delay = maxf(0.0, delay - step)
		for index in range(flights.size() - 1, -1, -1):
			var flight := flights[index]
			flight.age += step
			if flight.age >= flight.duration:
				flights.remove_at(index)
				land(flight)
			elif view:
				pose(flight, flight.age / flight.duration)
		try_launch()


func pose(flight: Flight, t: float) -> void:
	var u := smoothstep(0.10, 1.0, t)
	var lift := 4.0 * t * (1.0 - t)
	flight.cube.position = mouth.lerp(flight.target, u) + Vector3.UP * lift * flight.height
	flight.cube.rotation = Vector3(0.38 * lift, PI * u, 0.0)
	flight.cube.scale = Vector3.ONE * (1.0 + 0.14 * lift)
