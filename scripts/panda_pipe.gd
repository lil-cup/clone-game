extends Node3D

# Ключ pipe остаётся общим для сохранённых очередей, урока и симулятора.
const GROVE := preload("res://models/bamboo.glb")
const CANE_BENDS := [0.136, 0.109, 0.156, 0.078, 0.115]
var stock: Array[Dictionary] = []
var counter := Label3D.new()
var grove: Node3D
var parts: Array[MeshInstance3D] = []
var bends: Array[float] = []
var delays: Array[float] = []
var rustle: Tween


func _ready() -> void:
	grove = GROVE.instantiate()
	add_child(grove)
	var green := StandardMaterial3D.new()
	green.vertex_color_use_as_albedo = true
	green.roughness = 0.38
	for mesh in grove.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.material_override = green
		parts.append(mesh)
		var part := String(mesh.name)
		if part.begins_with("Cane"):
			var i := part.trim_prefix("Cane").to_int()
			bends.append(CANE_BENDS[i])
			delays.append((i % 3) * 0.016)
		elif part.begins_with("Sprout"):
			bends.append(0.265)
			delays.append(0.028)
		else:
			bends.append(0.22)
			delays.append(0.042)
	# Та же цифра, что у прежнего счётчика. Листья двигаются независимо.
	counter.font = Shooter.NUMBERS_FONT
	counter.font_size = 72
	counter.outline_size = 12
	counter.pixel_size = 0.022
	counter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	counter.no_depth_test = true
	counter.position = Vector3.UP * 2.33
	add_child(counter)


func refresh(animated := false) -> void:
	counter.text = str(stock.size())
	counter.visible = not stock.is_empty()
	if animated:
		if rustle:
			rustle.kill()
		rustle = create_tween()
		rustle.tween_method(_sway, 0.0, 0.61, 0.61)
	if stock.is_empty():
		if not animated:
			queue_free()
			return
		# Последняя панда уже в очереди. Уходит только сама роща.
		rustle.parallel().tween_property(grove, "scale", Vector3.ZERO, 0.18).set_delay(0.10)
		rustle.tween_callback(queue_free)


func _sway(elapsed: float) -> void:
	for i in parts.size():
		var part := parts[i]
		var t := clampf(elapsed - delays[i], 0.0, 0.56)
		var wave := sin(t * 23.5) * exp(-t * 5.2) * minf(1.0, (0.56 - t) * 15.0)
		var bend := bends[i] * 1.45 * wave
		var side := -1.0 if part.position.x < 0.0 else 1.0
		part.rotation = Vector3(-0.2 * bend, -side * bend * 0.62, -side * bend * 0.72)
