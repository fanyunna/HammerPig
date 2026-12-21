extends Node3D
## 左侧货架存钱罐陈列（ShelfLeft）：运行时实例化三个小猪存钱罐，仅视觉展示。
## 无碰撞体、无 Area3D、无交互逻辑。坐标全部暴露为导出变量，可在 Inspector 微调。

const PIG_BOTTOM_OFFSET := 0.661 # 存钱罐原点在竖直中心，底面距原点 0.661（模型实测）

@export var pig_scale := 0.32 # 三个存钱罐统一缩放
# 左货架三层板面顶部世界坐标 y（与右货架同款，可在 Inspector 微调）
@export var level1_board_y := 0.30   # 最上层板面
@export var level2_board_y := -0.315 # 中间层板面
@export var level3_board_y := -0.99  # 第三层板面
# 摆放位置：左货架横向中间（内部 x ≈ -2.12 ~ -0.12，中点 -1.12）
@export var pig_x := -1.12
@export var pig_z := 0.1 # 靠近板面亮面前区，视觉上贴面更明显

const PIGGY_BANK1 := preload("res://models/pig_banks/piggy_bank1.glb")
const PIGGY_BANK2 := preload("res://models/pig_banks/piggy_bank2.glb")
const PIGGY_BANK3 := preload("res://models/pig_banks/piggy_bank3.glb")


func _ready() -> void:
	_spawn(PIGGY_BANK1, level1_board_y)
	_spawn(PIGGY_BANK2, level2_board_y)
	_spawn(PIGGY_BANK3, level3_board_y)


func _rest_y(board_y: float) -> float:
	return board_y + PIG_BOTTOM_OFFSET * pig_scale # 底部贴紧板面亮面


func _spawn(scene: PackedScene, board_y: float) -> void:
	var pig: Node3D = scene.instantiate()
	pig.position = Vector3(pig_x, _rest_y(board_y), pig_z)
	pig.scale = Vector3.ONE * pig_scale # 旋转摆正，无附加角度
	add_child(pig)
