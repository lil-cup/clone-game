class_name PandaAmmoBatch
extends MultiMeshInstance3D

const ATLAS := preload("res://assets/panda_ammo_atlas.png")
const SHADER := preload("res://scripts/panda_ammo.gdshader")
const QUAD_SIZE := Vector2(128, 112) * 0.012

var transforms: Array[Transform3D] = []
var colors: Array[Color] = []
var tiles: PackedInt32Array


func setup(capacity: int) -> void:
	var quad := QuadMesh.new()
	quad.size = QUAD_SIZE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	transforms.resize(capacity)
	colors.resize(capacity)
	tiles.resize(capacity)
	tiles.fill(-1)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("atlas", ATLAS)
	material.render_priority = 1
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func update_labels(shooters: Array[Shooter]) -> void:
	var count := 0
	for shooter in shooters:
		if not shooter.visible or shooter.label:
			continue
		var placement := (shooter.transform * shooter.visual.transform).translated_local(Vector3.UP * Shooter.AMMO_HEIGHT)
		if transforms[count] != placement:
			multimesh.set_instance_transform(count, placement)
			transforms[count] = placement
		var tint := shooter.ammo_outline
		if colors[count] != tint or tiles[count] == -1:
			multimesh.set_instance_color(count, tint)
			colors[count] = tint
		var tile := 100 if shooter.hidden else shooter.ammo
		if tiles[count] != tile:
			multimesh.set_instance_custom_data(count, Color(tile / 100.0, 0, 0, 0))
			tiles[count] = tile
		count += 1
	if multimesh.visible_instance_count != count:
		multimesh.visible_instance_count = count
