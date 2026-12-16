extends Node3D

# Панды запаса остаются данными, пока не освободится выход трубы.
var stock: Array[Dictionary] = []
var counter := Label3D.new()


func _ready() -> void:
	section(1.46, 1.65, 0.83, Level.COLORS.D)
	section(1.82, 0.74, 1.78, Level.COLORS.H)
	section(1.70, 0.14, 2.19, Level.COLORS.G)
	section(1.32, 0.10, 2.24, Level.COLORS.N)
	counter.font = Shooter.NUMBERS_FONT
	counter.font_size = 72
	counter.outline_size = 12
	counter.pixel_size = 0.022
	counter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	counter.no_depth_test = true
	counter.position = Vector3.UP * 2.33
	add_child(counter)


func section(radius: float, height: float, y: float, color: Color) -> void:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	shape.radial_segments = 24
	var part := MeshInstance3D.new()
	part.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	part.material_override = material
	part.position.y = y
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


func refresh() -> void:
	counter.text = str(stock.size())
