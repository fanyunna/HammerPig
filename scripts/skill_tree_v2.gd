extends RefCounted
## Permanent progression data and purchase rules.
const LEGACY_ITEMS := [
	{"id": "watch", "name": "旧怀表", "desc": "开局资金 +¥20/级", "max": 3, "costs": [4, 8, 12]},
	{"id": "grip", "name": "健身房训练", "desc": "体力上限 +12/级，新局继承从次日生效", "max": 3, "costs": [4, 8, 12]},
	{"id": "ring", "name": "幸运训练", "desc": "暴击率 +1.5%/级", "max": 3, "costs": [5, 9, 14]},
	{"id": "abacus", "name": "商人算盘", "desc": "收益加成 +6%/级", "max": 3, "costs": [5, 9, 14]},
	{"id": "flask", "name": "咖啡因补给", "desc": "体力回复 +0.12/秒/级", "max": 3, "costs": [4, 8, 12]},
	{"id": "wrist", "name": "手腕训练", "desc": "挥锤冷却 -4%/级", "max": 3, "costs": [5, 9, 14]},
	{"id": "caffeine", "name": "耐力训练", "desc": "体力消耗速度 -5%/级", "max": 3, "costs": [5, 9, 14]},
	{"id": "force", "name": "握力强化", "desc": "挥锤基础伤害 +1/级", "max": 3, "costs": [6, 10, 16]},
	{"id": "heavy", "name": "重锤专精", "desc": "蓄满伤害 +1/级", "max": 2, "costs": [12, 22]},
	{"id": "rhythm", "name": "连击节奏", "desc": "三连后冷却 -6%/级", "max": 2, "costs": [10, 18]},
	{"id": "precision", "name": "精准打击", "desc": "五连后暴击 +3%/级", "max": 2, "costs": [12, 22]},
	{"id": "capital", "name": "启动资本", "desc": "开局资金 +¥35/级", "max": 2, "costs": [10, 18]},
	{"id": "rebate", "name": "还款返现", "desc": "实付账单返现 3%/级", "max": 2, "costs": [12, 22]},
	{"id": "salvage", "name": "碎瓷回收", "desc": "正收益击碎 +¥2/级", "max": 2, "costs": [12, 22]},
	{"id": "reserve", "name": "应急储备", "desc": "低体力自然消耗 -10%/级", "max": 2, "costs": [10, 18]},
	{"id": "breath", "name": "深呼吸", "desc": "有效命中回复 +0.5/级", "max": 2, "costs": [12, 22]},
	{"id": "fortune", "name": "意外之财", "desc": "额外金币触发率 +4%/级，触发时额外获得 50% 收益", "max": 3, "costs": [6, 10, 16]},
	{"id": "rarity", "name": "稀有嗅觉", "desc": "已解锁高价值猪的出现权重 +10%/级", "max": 3, "costs": [6, 10, 16]},
	{"id": "reach", "name": "宽幅锤击", "desc": "打击范围 +5%/级", "max": 3, "costs": [6, 10, 16]},
	{"id": "combo_income", "name": "连击赏金", "desc": "连击收益每层额外 +¥1/级", "max": 3, "costs": [6, 10, 16]},
	{"id": "combo_window", "name": "连击耐心", "desc": "连击保留时间 +0.2秒/级", "max": 3, "costs": [4, 8, 12]},
	{"id": "steady", "name": "稳住手腕", "desc": "空挥返还 0.25 体力/级", "max": 3, "costs": [5, 9, 14]},
	{"id": "aim", "name": "精准落点", "desc": "命中猪中心时伤害 +1/级", "max": 2, "costs": [10, 18]},
]
const SKILL_PREREQUISITES := {
	"grip": [], "ring": [], "force": [], "watch": [], "combo_window": [],
	"flask": [{"id":"grip", "level":1}], "caffeine": [{"id":"grip", "level":1}],
	"breath": [{"id":"flask", "level":2}], "reserve": [{"id":"caffeine", "level":2}],
	"precision": [{"id":"ring", "level":2}], "fortune": [{"id":"ring", "level":1}],
	"rarity": [{"id":"fortune", "level":2}],
	"wrist": [{"id":"force", "level":1}], "reach": [{"id":"force", "level":1}],
	"heavy": [{"id":"force", "level":2}], "rhythm": [{"id":"wrist", "level":2}],
	"abacus": [{"id":"watch", "level":1}], "capital": [{"id":"watch", "level":2}],
	"rebate": [{"id":"abacus", "level":2}], "salvage": [{"id":"abacus", "level":1}],
	"combo_income": [{"id":"rebate", "level":1}],
	"steady": [{"id":"combo_window", "level":1}], "aim": [{"id":"steady", "level":2}],
}
const SKILL_NODE_POS := {
	"grip": Vector2(350, 310), "flask": Vector2(245, 255),
	"caffeine": Vector2(245, 355), "breath": Vector2(140, 215),
	"reserve": Vector2(140, 320),
	"ring": Vector2(495, 270), "precision": Vector2(415, 207),
	"fortune": Vector2(565, 207), "rarity": Vector2(665, 207),
	"force": Vector2(655, 310), "wrist": Vector2(770, 310),
	"heavy": Vector2(790, 207), "rhythm": Vector2(890, 310),
	"reach": Vector2(760, 390),
	"watch": Vector2(630, 435), "abacus": Vector2(740, 470),
	"capital": Vector2(620, 530), "rebate": Vector2(835, 455),
	"salvage": Vector2(835, 530), "combo_income": Vector2(910, 400),
	"combo_window": Vector2(405, 440), "steady": Vector2(295, 475),
	"aim": Vector2(175, 515),
}
const SKILL_NODE_SIZE := Vector2(146, 68)

const BRANCH_NAMES := ["体力", "幸运", "锤子", "财富", "技巧"]
const BRANCH_NODES := [
	["grip", "flask", "caffeine", "breath", "reserve"],
	["ring", "precision", "fortune", "rarity"],
	["force", "wrist", "heavy", "rhythm", "reach"],
	["watch", "abacus", "capital", "rebate", "salvage", "combo_income"],
	["combo_window", "steady", "aim"],
]
const NODE_SLOTS := [
	Vector2(110, 360), Vector2(310, 260), Vector2(310, 455),
	Vector2(520, 260), Vector2(520, 455), Vector2(750, 360),
]

## 每级相对基础属性的变化，用于购买前预览。
const BONUS_STEPS := {
	"grip": [12.0, ""], "flask": [0.12, "/秒"], "caffeine": [-5.0, "%"],
	"breath": [0.5, ""], "reserve": [-10.0, "%"],
	"ring": [1.5, "%"], "precision": [3.0, "%"], "fortune": [4.0, "%"], "rarity": [10.0, "%"],
	"force": [1.0, ""], "wrist": [-4.0, "%"], "heavy": [1.0, ""],
	"rhythm": [-6.0, "%"], "reach": [5.0, "%"],
	"watch": [20.0, "金币"], "capital": [35.0, "金币"], "abacus": [6.0, "%"],
	"rebate": [3.0, "%"], "salvage": [2.0, "金币"], "combo_income": [1.0, "金币"],
	"combo_window": [0.2, "秒"], "steady": [0.25, ""], "aim": [1.0, ""],
}

static func bonus_preview(id: String, lv: int, full: bool) -> String:
	var step: Array = BONUS_STEPS.get(id, [1.0, ""])
	var amount := float(step[0])
	var unit := String(step[1])
	var current := float(lv) * amount
	var next := float(lv + 1) * amount
	var prefix := "+" if amount > 0.0 else ""
	var result := prefix + String.num(current, 2) + unit
	if not full:
		result += " → " + prefix + String.num(next, 2) + unit
	return result

## 金币价格按购买等级递增。已拥有的技能等级不受价格调整影响。
## 仅入门第一级保留低价；第二级起及后期节点统一 200 以上。
const COIN_PRICES := {
	4: [20, 260, 580],
	5: [30, 310, 670],
	6: [45, 380, 860],
	10: [260, 820],
	12: [360, 1080],
}

static func level(levels: Dictionary, id: String) -> int:
	return maxi(0, int(levels.get(id, 0)))

static func next_cost(levels: Dictionary, id: String) -> int:
	for item in LEGACY_ITEMS:
		if String(item.id) != id:
			continue
		for req in SKILL_PREREQUISITES.get(id, []):
			if level(levels, String(req.id)) < int(req.level):
				return -1
		var lv := level(levels, id)
		if lv >= int(item.max):
			return -1
		var prices: Array = COIN_PRICES[int(item.costs[0])]
		return int(prices[lv])
	return -1

static func route(id: String) -> int:
	for i in range(BRANCH_NODES.size()):
		if id in BRANCH_NODES[i]:
			return i
	return 0

static func node_position(id: String) -> Vector2:
	return Vector2(SKILL_NODE_POS.get(id, Vector2.ZERO))

static func rebate(amount: int, lv: int) -> int:
	return floori(float(maxi(0, amount)) * 0.03 * lv)

static func decay_multiplier(ratio: float, lv: int) -> float:
	return 1.0 - 0.10 * lv if ratio <= 0.30 else 1.0
