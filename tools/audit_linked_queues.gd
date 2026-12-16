extends "res://tools/audit_reserve_queues.gd"


func _initialize() -> void:
	builder = preload("res://tools/linked_queues.gd").new()
	super._initialize()
