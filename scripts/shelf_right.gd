extends Node3D
## 右侧货架道具陈列（ShelfRight）：运行时实例化技能道具模型。
## 无碰撞体、无 Area3D；点击命中由 shop_panel 按模型屏幕包围盒计算，弹出技能介绍卡。
## 三层板面顶部 y 与摆放坐标全部暴露为导出变量，可直接在编辑器 Inspector 微调。

const ITEM_BOTTOM_OFFSET := 1.0 # 道具模型原点在竖直中心，底面距原点约 1.0（归一化尺寸）

## 点击弹卡用的展示信息（名称 / 售价 / 技能 / 介绍），挂在模型节点的 meta 上供 shop_panel 读取
const ITEM_CATALOG := {
	"energy_drink": {
		"name": "能量饮料",
		"price": 30,
		"skill": "体力瞬回",
		"desc": "高强度提神饮品，使用后立刻恢复 20 点体力值。快速补满挥锤消耗的耐力，无需等待冷却，随时高强度敲打存钱罐。",
	},
	"rubber_stamp": {
		"name": "延期印章",
		"price": 80,
		"skill": "账单延期",
		"desc": "官方合规印章，专属还债辅助道具。使用后可将当前到期账单的截止时间延后 2 天，争取更多打钱还债的缓冲时间，规避逾期惩罚。",
	},
	"hourglass": {
		"name": "时光沙漏",
		"price": 95,
		"skill": "时间缓流（30 秒限时）",
		"desc": "操控流逝的时间之力，使用后触发 3 秒备战倒计时，随后 30 秒内全场存钱小猪移动速度大幅降低。让逃窜的小猪变慢，轻松瞄准、稳定输出。",
	},
}

@export var item_scale := 0.2268 # 三个道具统一缩放（0.324 × 0.7，在当前 1.5 倍基础上缩到 0.7 倍）
# 右货架板面顶部世界坐标 y（按 market_stall_clean.glb 实测；板面略微前高后低，按各道具实际摆放深度取值）
@export var level1_board_y := 0.2406  # 最上层板面（道具摆放深度 place_z 处）
@export var level2_board_y := -0.4397 # 中间层板面（印章前移后的深度 stamp_z 处）
@export var level3_board_y := -0.99 # 第三层板面（暂空预留）
# 摆放深度（板面前后方向的公共位置）
@export var place_z := 0.05

const ENERGY_DRINK := preload("res://models/skill_items/energy_drink.glb")
const HOURGLASS := preload("res://models/skill_items/hourglass.glb")
const RUBBER_STAMP := preload("res://models/skill_items/rubber_stamp.glb")

# 第一层两个道具的横向位置（右货架内部 x ≈ 0.12 ~ 2.12）
@export var drink_x := 0.62
@export var hourglass_x := 1.60
# 第二层橡皮章与上层 energy_drink 左右对齐（正下方），并前移到板面靠外边缘
@export var stamp_x := 0.62
@export var stamp_z := 0.46 # 板面前缘约在 z≈0.60，印章前沿约 0.53，留一点余量不悬空


func _ready() -> void:
	var l1_y := _rest_y(level1_board_y)
	_spawn(ENERGY_DRINK, Vector3(drink_x, l1_y, place_z), "energy_drink")
	_spawn(HOURGLASS, Vector3(hourglass_x, l1_y, place_z), "hourglass")
	_spawn(RUBBER_STAMP, Vector3(stamp_x, _rest_y(level2_board_y), stamp_z), "rubber_stamp")
	# 第三层（level3_board_y）暂空预留


func _rest_y(board_y: float) -> float:
	return board_y + ITEM_BOTTOM_OFFSET * item_scale # 底部贴紧板面亮面


func _spawn(scene: PackedScene, pos: Vector3, id: String) -> void:
	var item: Node3D = scene.instantiate()
	item.position = pos
	item.scale = Vector3.ONE * item_scale # 摆正旋转，无附加角度
	var info: Dictionary = ITEM_CATALOG[id]
	item.set_meta("display_name", String(info["name"]))
	item.set_meta("description", String(info["desc"]))
	item.set_meta("item_id", id)
	item.set_meta("item_kind", "item") # 背包按类型分流：消耗型道具进技能道具区
	item.set_meta("item_price", int(info["price"]))
	item.set_meta("item_skill", String(info["skill"]))
	item.set_meta("item_repeatable", true) # 消耗型道具，可重复购买
	item.set_meta("model_path", scene.resource_path) # 介绍卡预览视口按同一模型重新实例化
	add_child(item)
