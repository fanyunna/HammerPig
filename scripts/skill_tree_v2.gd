extends RefCounted
## Permanent progression data and purchase rules.
const LEGACY_ITEMS := [
	{"id": "watch", "name": "旧怀表", "desc": "开局资金 +¥20/级", "max": 3, "costs": [4, 8, 12]},
	{"id": "grip", "name": "健身房训练", "desc": "体力上限 +12/级", "max": 3, "costs": [4, 8, 12]},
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
]
const SKILL_PREREQUISITES := {"watch": [], "grip": [], "ring": [{"id":"grip", "level":1}], "abacus": [{"id":"watch", "level":1}], "flask": [{"id":"grip", "level":1}], "wrist": [{"id":"grip", "level":1}], "caffeine": [{"id":"flask", "level":1}], "force": [{"id":"grip", "level":1}, {"id":"wrist", "level":1}], "heavy": [{"id":"force", "level":2}], "rhythm": [{"id":"wrist", "level":2}], "precision": [{"id":"ring", "level":2}], "capital": [{"id":"watch", "level":2}], "rebate": [{"id":"abacus", "level":2}], "salvage": [{"id":"abacus", "level":2}], "reserve": [{"id":"caffeine", "level":2}], "breath": [{"id":"flask", "level":2}]}
const SKILL_NODE_POS := {
	"grip": Vector2(90, 190),
	"ring": Vector2(308, 190),
	"precision": Vector2(526, 190),
	"heavy": Vector2(744, 190),
	"wrist": Vector2(90, 284),
	"rhythm": Vector2(308, 284),
	"force": Vector2(526, 284),
	"watch": Vector2(90, 378),
	"capital": Vector2(308, 378),
	"abacus": Vector2(526, 378),
	"rebate": Vector2(744, 378),
	"flask": Vector2(90, 472),
	"caffeine": Vector2(308, 472),
	"reserve": Vector2(526, 472),
	"breath": Vector2(744, 472),
	"salvage": Vector2(744, 284),
}
const SKILL_NODE_SIZE := Vector2(198, 76)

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
		return -1 if lv >= int(item.max) else int(item.costs[lv])
	return -1

static func route(id: String) -> int:
	if id in ["watch", "capital", "abacus", "rebate", "salvage"]:
		return 1
	if id in ["grip", "flask", "caffeine", "reserve", "breath"]:
		return 2
	return 0

static func rebate(amount: int, lv: int) -> int:
	return floori(float(maxi(0, amount)) * 0.03 * lv)

static func decay_multiplier(ratio: float, lv: int) -> float:
	return 1.0 - 0.10 * lv if ratio <= 0.30 else 1.0
