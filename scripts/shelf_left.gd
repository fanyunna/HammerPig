extends Node3D
## 左侧货架陈列（ShelfLeft）：道具商店页逐层摆放技能锤，仅视觉展示。
## 无碰撞体、无 Area3D、无交互逻辑；摆放坐标与缩放均可在 Inspector 微调。

const TOY_HAMMER := preload("res://models/skill_harmmers/toy harmmer.glb")
const SHOCK_HAMMER := preload("res://models/skill_harmmers/Shock Harmmer.glb")
const GOLDEN_HAMMER := preload("res://models/skill_harmmers/Golden  Hammer.glb")

## 点击弹卡用的展示信息（名称 / 售价 / 技能 / 介绍），挂在模型节点的 meta 上供 shop_panel 读取
const HAMMER_CATALOG := {
	"toy": {
		"name": "玩具锤",
		"price": 100,
		"skill": "快速敲击",
		"desc": "轻巧快速：单锤造成 120% 伤害，没有范围伤害；挥锤间隔最短、敲击频率最高，适合靠连击抢节奏。",
	},
	"shock": {
		"name": "电击锤",
		"price": 300,
		"skill": "电弧连锁",
		"desc": "命中主目标造成 150% 伤害，并自动释放电弧连锁命中点周围 2.5 米内最多 4 只存钱罐，各受 60% 伤害；无需额外按键，命中即触发。",
	},
	"golden": {
		"name": "黄金锤",
		"price": 500,
		"skill": "高额重击",
		"desc": "纯单体高额重击：命中造成 200% 伤害，没有连锁或范围伤害；挥锤间隔最长、攻速最慢，适合针对高血量存钱罐一击敲碎。",
	},
}

@export var hammer_scale := 0.384 # 电击锤、玩具锤的统一缩放（基准 0.32 的 1.2 倍）
@export var golden_scale := 0.384 # 黄金锤缩放（与另外两把一致）
@export var level2_board_y := -0.215 # 最上层板顶部，黄金锤所在层
@export var level3_board_y := -0.99 # 第二层层板顶部，电击锤所在层
@export var level4_board_y := -1.77 # 最下层板顶部，玩具锤所在层
@export var hammer_x := -1.12 # 左货架内部横向中点（内部 x ≈ -2.12 ~ -0.12）
@export var top_place_z := 0.18 # 最上层锤子的板面前后位置
@export var middle_place_z := 0.18 # 中层锤子的板面前后位置
@export var bottom_place_z := 0.28 # 最下层锤子的板面前后位置（靠近层板外沿）
@export var lift := 0.16 # 电击锤上抬量：在贴面基础上整体上抬，只让锤柄末端刚好接触层板
@export var golden_lift := 0.02 # 黄金锤上抬量，锤柄末端直接落在层板上
@export var toy_lift := 0.16 # 玩具锤上抬量（比电击锤高 0.02）
# 模型本身是 metallic=1 的纯金属材质，而商店场景没有环境反射（无天空、无反射探针），
# 金属没有反射可采就会发黑；这里压低金属度、收一点粗糙度，让金色在货架灯光下正常显示
@export var golden_metallic := 0.25
@export var golden_roughness := 0.45


func _ready() -> void:
	# 自上而下每层一把锤子，横向都对齐左货架中部
	var golden: Node3D = _spawn(GOLDEN_HAMMER, level2_board_y, top_place_z, golden_lift, golden_scale, "golden")
	_tune_golden(golden)
	_spawn(SHOCK_HAMMER, level3_board_y, middle_place_z, lift, hammer_scale, "shock")
	_spawn(TOY_HAMMER, level4_board_y, bottom_place_z, toy_lift, hammer_scale, "toy")


func _spawn(scene: PackedScene, board_y: float, z: float, lift_y: float, s: float, id: String) -> Node3D:
	var hammer: Node3D = scene.instantiate()
	hammer.scale = Vector3.ONE * s
	add_child(hammer)
	# 先按包围盒把底面贴到层板，再按需上抬，只让锤柄末端落在板面上
	var box := _local_aabb(hammer)
	hammer.position = Vector3(
		hammer_x - box.get_center().x,
		board_y - box.position.y + lift_y,
		z - box.get_center().z)
	_attach_catalog_meta(hammer, id, scene.resource_path)
	return hammer


## 写入展示信息：shop_panel 点击锤子时按 meta 弹技能介绍卡
func _attach_catalog_meta(hammer: Node3D, id: String, model_path: String) -> void:
	var info: Dictionary = HAMMER_CATALOG.get(id, {})
	hammer.set_meta("item_id", id)
	hammer.set_meta("item_kind", "hammer") # 背包按类型分流：锤子进锤子区
	hammer.set_meta("display_name", String(info.get("name", "锤子")))
	hammer.set_meta("item_price", int(info.get("price", 0)))
	hammer.set_meta("item_skill", String(info.get("skill", "")))
	hammer.set_meta("description", String(info.get("desc", "")))
	hammer.set_meta("model_path", model_path) # 介绍卡预览视口按同一模型重新实例化


## 黄金锤材质微调：只作用于这一个模型，不改变场景环境与其他陈列
func _tune_golden(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var tuned: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				tuned.metallic = golden_metallic
				tuned.roughness = golden_roughness
				mi.set_surface_override_material(i, tuned)


func _local_aabb(root: Node3D) -> AABB:
	# 合并所有网格的包围盒，并换算到 root 的局部坐标系
	var out := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mesh_inst := node as MeshInstance3D
			var xf := root.global_transform.affine_inverse() * mesh_inst.global_transform
			var box: AABB = xf * mesh_inst.get_aabb()
			out = box if first else out.merge(box)
			first = false
		stack.append_array(node.get_children())
	return out
