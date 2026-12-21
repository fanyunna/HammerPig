extends Node3D
## 右侧货架道具陈列（ShelfRight）：运行时实例化技能道具模型，仅视觉展示。
## 无碰撞体、无 Area3D、无交互逻辑。
## 三层板面顶部 y 与摆放坐标全部暴露为导出变量，可直接在编辑器 Inspector 微调。

const ITEM_BOTTOM_OFFSET := 1.0 # 道具模型原点在竖直中心，底面距原点约 1.0（归一化尺寸）

@export var item_scale := 0.216 # 三个道具统一缩放（原 0.18 × 1.2）
# 右货架板面顶部世界坐标 y（目测标定，后续在编辑器微调）
@export var level1_board_y := 0.30  # 最上层板面
@export var level2_board_y := -0.315 # 中间层板面
@export var level3_board_y := -0.99 # 第三层板面（暂空预留）
# 摆放深度（板面前后方向的公共位置）
@export var place_z := 0.05

const ENERGY_DRINK := preload("res://models/skill_items/energy_drink.glb")
const HOURGLASS := preload("res://models/skill_items/hourglass.glb")
const RUBBER_STAMP := preload("res://models/skill_items/rubber_stamp.glb")

# 第一层两个道具的横向位置（右货架内部 x ≈ 0.12 ~ 2.12）
@export var drink_x := 0.62
@export var hourglass_x := 1.60
# 第二层橡皮章与上层 energy_drink 左右对齐（正下方）
@export var stamp_x := 0.62


func _ready() -> void:
	var l1_y := _rest_y(level1_board_y)
	_spawn(ENERGY_DRINK, Vector3(drink_x, l1_y, place_z), "能量饮料", "使用后可恢复二十体力值")
	_spawn(HOURGLASS, Vector3(hourglass_x, l1_y, place_z), "时光沙漏", "使用后30秒内可以使小猪变慢")
	_spawn(RUBBER_STAMP, Vector3(stamp_x, _rest_y(level2_board_y), place_z), "延期印章", "使用后可以将一张临期账单的截止日期后调两天")
	# 第三层（level3_board_y）暂空预留


func _rest_y(board_y: float) -> float:
	return board_y + ITEM_BOTTOM_OFFSET * item_scale # 底部贴紧板面亮面


func _spawn(scene: PackedScene, pos: Vector3, item_name: String, desc: String) -> void:
	var item: Node3D = scene.instantiate()
	item.position = pos
	item.scale = Vector3.ONE * item_scale # 摆正旋转，无附加角度
	item.set_meta("display_name", item_name) # 悬浮提示卡片用
	item.set_meta("description", desc)
	add_child(item)
