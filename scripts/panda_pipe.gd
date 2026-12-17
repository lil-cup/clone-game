extends Node3D

# Панды запаса остаются данными, пока не освободится выход трубы.
var stock: Array[Dictionary] = []
var counter := Label3D.new()


func _ready() -> void:
	section(1.28, 1.46, 0.75, Color("514987"))
	section(1.59, 0.80, 1.51, Color("8475cc"))
	section(1.51, 0.35, 1.89, Color("cecaff"))
	section(1.25, 0.18, 2.02, Color("39316b"))
	section(1.09, 0.15, 2.08, Color("6866b3"))
	counter.font = Shooter.NUMBERS_FONT
	counter.font_size = 72
	counter.outline_size = 12
	counter.pixel_size = 0.022
	counter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	counter.no_depth_test = true
	counter.position = Vector3.UP * 2.33
	add_child(counter)


func section(radius: float, height: float, y: float, color: Color) -> void:
	var shape := RoundedBox.make(Vector3(radius * 2, radius * 2, radius * 2), radius * 0.77, 6)
	var part := MeshInstance3D.new()
	part.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.26
	part.material_override = material
	part.scale.y = height / (radius * 2)
	part.position.y = y
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


func refresh() -> void:
	var value := str(stock.size())
	if value != counter.text and not counter.text.is_empty():
		var pulse := create_tween()
		pulse.tween_property(self, "scale", Vector3(1.05, 0.8, 1.05), 0.08)
		pulse.tween_property(self, "scale", Vector3.ONE, 0.13)
	counter.text = value
