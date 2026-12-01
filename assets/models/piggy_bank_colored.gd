extends Node3D
class_name ColoredPiggyBank

const SOURCE_MODEL: PackedScene = preload("res://assets/models/piggy_bank.fbx")
const PIG_SHADER: Shader = preload("res://assets/models/piggy_bank_cartoon.gdshader")

@export var model_scale := 100.0

func _ready() -> void:
	var model := SOURCE_MODEL.instantiate() as Node3D
	model.name = "PiggyBankMesh"
	model.scale = Vector3.ONE * model_scale
	add_child(model)
	var colored := ShaderMaterial.new()
	colored.shader = PIG_SHADER
	for mesh_node in model.find_children("*", "MeshInstance3D", true, false):
		(mesh_node as MeshInstance3D).material_override = colored
