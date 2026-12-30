extends Node3D
# Лоток использует общий набор деталей Blender. Состояние меняется при прилёте снаряда.
var meshes := {}
var shells: Dictionary[Vector2i, MeshInstance3D] = {}
var scars: Dictionary[Vector2i, int] = {}
var strengths: Dictionary[Vector2i, int] = {}


func build(board: Level, box: Rect2i) -> void:
	var kit: Node3D = load("res://models/egg_kit.glb").instantiate()
	for part in kit.find_children("*", "MeshInstance3D", true, false):
		meshes[part.name] = part.mesh
	kit.free()
	position = Vector3(box.position.x + box.size.x * 0.5, 0, box.position.y + box.size.y * 0.5)
	# Шаг лунок модели равен двум, текущие карты отводят одну клетку на яйцо.
	scale = Vector3.ONE * 0.5
	var base := piece(self, "Tray" + str(box.get_area()))
	if box.size.y > box.size.x:
		base.rotation.y = PI * 0.5
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var cell := Vector2i(x, y)
			var egg := piece(self, "Egg")
			egg.position = (Vector3(x + 0.5, 0, y + 0.5) - position) * 2.0
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Level.COLORS[board.get_cell(x, y)]
			mat.roughness = 0.245
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			egg.material_override = mat
			shells[cell] = egg
			strengths[cell] = 1 + board.covers.get(cell, 0)


func piece(parent: Node3D, key: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = key
	part.mesh = meshes[key]
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func crack(cell: Vector2i) -> void:
	if not shells.has(cell):
		return
	var egg := shells[cell]
	var previous: int = scars.get(cell, 0)
	var total := mini(6, previous + 6 / maxi(1, strengths[cell] - 1))
	scars[cell] = total
	var motion := egg.create_tween()
	motion.tween_method(flex.bind(egg), 0.0, 0.40, 0.40)
	for i in range(previous, total):
		var mark := piece(egg, "Scar" + str(i))
		mark.hide()
		motion.parallel().tween_callback(mark.show).set_delay((i - previous) * 0.028)


func flex(t: float, egg: MeshInstance3D) -> void:
	var amount := sin(t * 30) * exp(-t * 10) * (1.0 - smoothstep(0.3, 0.4, t))
	egg.scale = Vector3(1 + 0.068 * amount, 1 - 0.115 * amount, 1 + 0.068 * amount)
	egg.rotation.z = 0.102 * amount


func break_shell(cell: Vector2i) -> bool:
	if not shells.has(cell):
		return false
	var egg := shells[cell]
	shells.erase(cell)
	scars.erase(cell)
	strengths.erase(cell)
	egg.hide()
	egg.queue_free()
	for i in 10:
		var chip := piece(self, "Piece" + str(i))
		chip.material_override = egg.material_override
		chip.position = egg.position
		var animation := chip.create_tween()
		animation.tween_method(scatter.bind(chip, egg.position, i), 0.0, 1.0, 0.55)
		animation.tween_callback(chip.queue_free)
	return true


func scatter(q: float, chip: MeshInstance3D, at: Vector3, i: int) -> void:
	var center := chip.mesh.get_aabb().get_center()
	var dir := Vector3(center.x, 0, center.z).normalized()
	var offset := dir * q * (0.72 + 0.1 * (i % 3))
	offset.y = q * (2.5 + 0.32 * (i % 4)) - 5.0 * q * q
	var spin := Basis(Vector3.UP.cross(dir).normalized(), q * (2.9 + 0.35 * (i % 5)))
	var size := maxf(0.001, (1.0 - smoothstep(0.4, 1.0, q)) * (1.0 - 0.54 * smoothstep(0, 0.52, q)))
	chip.transform = Transform3D(spin.scaled(Vector3.ONE * size), at + center + offset - spin * center * size)


func finish() -> void:
	var fade := create_tween()
	fade.tween_property(self, "scale", Vector3.ONE * 0.001, 0.25).set_delay(0.4).set_trans(Tween.TRANS_SINE)
	fade.tween_callback(queue_free)
