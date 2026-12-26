extends RefCounted
## Run-only card state. Damage waves are iterative and visit each pig at most once.
const DEFINITIONS = {
	"heavy": ["重锤改造", "进化", ["伤害 +1", "累计伤害 +2 / 范围 +10%", "每三次命中产生爆破", "爆破伤害 +1 / 击碎额外 ¥5"]],
	"lucky": ["幸运马蹄铁", "进化", ["暴击率 +5%", "累计暴击率 +10%", "暴击额外 ¥3", "每累计三次暴击额外 ¥12"]],
	"chain": ["连锁破碎", "进化", ["击碎伤害附近一个目标", "击碎伤害附近两个目标", "允许传播 / 最多八个目标", "连锁击碎额外 ¥5"]],
	"overdrive": ["过载引擎", "代价", ["冷却 -20% / 每锤体力 +1"]],
	"devil": ["恶魔契约", "代价", ["收益 +40% / 体力上限 -20%"]],
	"tax": ["贪婪税", "代价", ["收益 +35% / 每30秒新增一张 ¥20 账单，3天后到期"]],
	"berserker": ["狂战士训练", "任务", ["命中15/30/50次自动成长", "攻速 +10%", "每10次命中狂暴4秒", "狂暴体力消耗 -30%"]],
	"hunter": ["猎猪执照", "任务", ["击碎10/25/50/100只成长", "收益 +10%", "收益 +20%", "收益 +30% / 百只奖励 ¥40"]],
	"broker": ["债务操盘手", "任务", ["还清1/2/3/5张成长", "每次还款额外恢复3体力", "每次还款额外恢复6体力", "每次还款额外恢复9体力"]],
	"loan": ["酒馆赊账", "代价", ["立得 ¥45；挥锤冷却 +15%"]],
	"insurance": ["破罐保险", "代价", ["正收益 −10%；每三次空挥返 2 体力"]],
	"focus": ["校准锤", "进化", ["空挥后，下次命中 +1 伤害", "空挥后，下次命中 +2 伤害", "空挥后，下次命中 +2 伤害并恢复 2 体力", "空挥后，下次命中 +3 伤害并恢复 2 体力"]],
	"spurs": ["赶路马刺", "进化", ["至少 3 连击时冷却 −10%", "至少 3 连击时冷却 −15%", "至少 3 连击时冷却 −20%", "至少 3 连击时冷却 −25%"]],
	"collector": ["收据收藏家", "任务", ["还清 1/3/5 张账单自动成长", "每次还账返 ¥2", "每次还账返 ¥4", "每次还账返 ¥6"]],
	"steadiness": ["稳手学徒", "任务", ["打出 2/4/6 组五连击成长", "挥锤体力减 0.25", "挥锤体力累计减 0.5", "挥锤体力累计减 0.75"]],
	"long_handle": ["长柄重锤", "代价", ["范围 +20%；挥锤冷却 +10%"]],
	"frugal": ["节俭握把", "代价", ["每锤省 0.5 体力；正收益 −10%"]],
	"scrap": ["碎瓷回收", "进化", ["每三只普通击碎奖励 ¥2", "每三只普通击碎奖励 ¥4", "每三只普通击碎奖励 ¥6", "每三只普通击碎奖励 ¥8"]],
	"artisan": ["破罐工匠", "任务", ["普通击碎 4/8/12 只成长", "挥锤冷却 −3%", "挥锤冷却 −6%", "挥锤冷却 −9%"]]
}
const RETIRED_CARDS := ["insurance", "frugal", "artisan", "collector"]
const GOALS = {
	"berserker": [15, 30, 50], "hunter": [10, 25, 50, 100], "broker": [1, 2, 3, 5],
	"collector": [1, 3, 5], "steadiness": [2, 4, 6], "artisan": [4, 8, 12]
}
## 卡片落在技能树的哪条分支：0 体力 / 1 幸运 / 2 锤子 / 3 财富 / 4 技巧。
## HUD 的「本局构筑」五条进度靠它决定选卡之后哪一条亮起来。
const BRANCH_OF = {
	"light": 0, "stamina": 0, "insurance": 0, "frugal": 0, "steadiness": 0,
	"lucky": 1,
	"damage": 2, "reach": 2, "heavy": 2, "long_handle": 2, "chain": 2, "berserker": 2,
	"greed": 3, "devil": 3, "tax": 3, "hunter": 3, "broker": 3, "loan": 3, "collector": 3, "scrap": 3,
	"swift": 4, "overdrive": 4, "focus": 4, "spurs": 4, "artisan": 4
}
var scrap_breaks := 0
var insurance_misses := 0
var focus_armed := false
var panel_open := false
var levels: Dictionary = {}
var counts: Dictionary = {}
var effective_hits := 0
var lucky_crit_count := 0
var tax_timer := 0.0
var rage := 0.0
var effects: Array[Dictionary] = []
var final_paid: Dictionary = {}
var base_cards: Dictionary = {} # 伤害/轻柄这类基础卡不在 DEFINITIONS 里，构筑面板单独记一份
var branch_flash: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]


func reset() -> void:
	scrap_breaks = 0
	insurance_misses = 0
	focus_armed = false
	panel_open = false
	levels.clear()
	counts.clear()
	final_paid.clear()
	base_cards.clear()
	effective_hits = 0
	lucky_crit_count = 0
	tax_timer = 0.0
	rage = 0.0
	effects.clear()
	for i in range(branch_flash.size()):
		branch_flash[i] = 0.0


func level(id: String) -> int:
	return int(levels.get(id, 0))


func prepare_pool(original: Array[Dictionary], allow_tax := false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card in original:
		if String(card.id) != "heavy":
			result.append(card)
	for id in DEFINITIONS:
		if id in RETIRED_CARDS or (id == "tax" and not allow_tax):
			continue
		var d: Array = DEFINITIONS[id]
		var owned := level(id)
		if (d[1] == "进化" and owned >= 4) or (d[1] != "进化" and owned > 0):
			continue
		var target := owned + 1
		var description := String(d[2][target - 1])
		if d[1] == "任务":
			description = String(d[2][0])
		if d[1] == "进化" and target < 4:
			description += "\n下级：" + String(d[2][target])
		result.append(
			{
				"id": id,
				"name": String(d[0]) + " Lv." + str(target),
				"desc": String(d[1]) + "\n" + description,
				"icon": "!" if d[1] == "代价" else "↑",
				"color": "#e8836b" if d[1] == "代价" else "#75c7b2"
			}
		)
	return result


func acquire(id: String, game) -> void:
	if not DEFINITIONS.has(id):
		return
	var d: Array = DEFINITIONS[id]
	var old := level(id)
	if (d[1] != "进化" and old > 0) or old >= 4:
		return
	levels[id] = old + 1
	if id == "heavy":
		if old < 2:
			game.hammer_damage_bonus += 1
		if old == 1:
			game.hammer_reach_multiplier += 0.1
		if old == 2:
			effective_hits = 0
	if id == "devil":
		game.settings["stamina_max"] = maxf(20.0, float(game.settings.stamina_max) * 0.8)
		game.stamina = minf(game.stamina, float(game.settings.stamina_max))
	if id == "long_handle":
		game.hammer_reach_multiplier += 0.2
	if id == "loan":
		game.score += 45
	if GOALS.has(id):
		counts[id] = 0


## 每次选卡都记一笔：点亮对应分支的构筑条；基础卡不进 DEFINITIONS，但要能在 C 面板里看到。
func note_pick(card: Dictionary) -> void:
	var id := String(card.get("id", ""))
	var branch := int(BRANCH_OF.get(id, -1))
	if branch >= 0 and branch < branch_flash.size():
		branch_flash[branch] = 1.0
	if DEFINITIONS.has(id):
		return
	if base_cards.has(id):
		base_cards[id]["count"] = int(base_cards[id]["count"]) + 1
	else:
		base_cards[id] = {
			"name": String(card.get("name", id)),
			"desc": String(card.get("desc", "")),
			"count": 1
		}


func cost(game) -> float:
	var value := maxf(
		1.0,
		(
			float(game.settings.get("stamina_cost", 4))
			- game.stamina_cost_reduction
			- (0.5 if level("frugal") > 0 else 0.0)
			- maxi(0, level("steadiness") - 1) * 0.25
			+ (1.0 if level("overdrive") > 0 else 0.0)
		)
	)
	if rage > 0 and level("berserker") >= 4:
		value *= 0.7
		if level("overdrive") > 0 and game.stamina_cost_reduction > 0:
			value *= 0.5
	return maxf(0.5, value)


func cooldown(game) -> float:
	var value: float = (
		float(game.settings.swing_cooldown) * game.swing_cooldown_mul()
		- game.hammer_cooldown_reduction
	)
	if level("overdrive") > 0:
		value *= 0.8
	if level("berserker") >= 2:
		value *= 0.9
	if level("loan") > 0:
		value *= 1.15
	var spurs := level("spurs")
	if spurs > 0 and game.combo_timer > 0.0 and game.combo_count >= 3:
		value *= 0.95 - spurs * 0.05
	if level("long_handle") > 0:
		value *= 1.1
	value *= 1.0 - maxi(0, level("artisan") - 1) * 0.03
	return maxf(0.08, value)


func damage_bonus() -> int:
	return 1 if rage > 0 else 0


func register_miss(game) -> void:
	if level("focus") > 0:
		focus_armed = true
	if level("insurance") == 0:
		return
	insurance_misses += 1
	if insurance_misses == 3:
		insurance_misses = 0
		restore_stamina(game, 2.0)
		notify(game, "破罐保险 · 回体")


func consume_focus(game) -> int:
	if not focus_armed:
		return 0
	focus_armed = false
	var rank := level("focus")
	if rank >= 3:
		restore_stamina(game, 2.0)
	return 3 if rank == 4 else mini(rank, 2)


func restore_stamina(game, amount: float) -> void:
	game.stamina = minf(float(game.settings.stamina_max), game.stamina + amount)


func record_payment(game) -> void:
	progress("broker", game)
	if level("collector") == 0:
		return
	progress("collector", game)
	var rebate := (level("collector") - 1) * 2
	if rebate > 0:
		game.score += rebate
		notify(game, "收据返现 +¥" + str(rebate))


func income_multiplier() -> float:
	return (
		(0.9 if level("frugal") > 0 else 1.0)
		* (0.9 if level("insurance") > 0 else 1.0)
		* (1.4 if level("devil") > 0 else 1.0)
		* (1.35 if level("tax") > 0 else 1.0)
		* (1.0 + maxf(0.0, level("hunter") - 1) * 0.1)
	)


## Only successful direct breaks with positive base value count.
## Negative-value pigs, chain/explosion kills and wheel prizes are excluded.
func direct_break_bonus(game) -> int:
	progress("artisan", game)
	if level("scrap") == 0:
		return 0
	scrap_breaks = (scrap_breaks + 1) % 3
	if scrap_breaks != 0:
		return 0
	var amount := level("scrap") * 2
	notify(game, "碎瓷回收 +¥" + str(amount))
	return amount


func secondary_reward(game) -> int:
	var reward := 5 if level("chain") >= 4 or level("heavy") >= 4 else 0
	if level("heavy") > 0 and level("chain") > 0 and game.hammer_reach_multiplier > 1.1:
		reward += 3
	return reward


func roll_critical() -> bool:
	var chance := 0.1 if level("lucky") >= 2 else (0.05 if level("lucky") == 1 else 0.0)
	return randf() < chance


func critical_reward(critical: bool, game) -> void:
	if not critical:
		return
	var rank := level("lucky")
	if rank >= 3:
		game.score += 3
	if rank >= 4:
		lucky_crit_count += 1
		if lucky_crit_count >= 3:
			lucky_crit_count = 0
			game.score += 12
			notify(game, "幸运连锁 +¥12")


func progress(id: String, game) -> void:
	if level(id) == 0:
		return
	var goals: Array = GOALS[id]
	counts[id] = int(counts.get(id, 0)) + 1
	if id == "collector" or id == "steadiness" or id == "artisan":
		counts[id] = mini(int(counts[id]), int(goals.back()))
	while level(id) < 4 and int(counts[id]) >= int(goals[level(id) - 1]):
		levels[id] = level(id) + 1
		notify(game, String(DEFINITIONS[id][0]) + " Lv." + str(level(id)))
	if id == "berserker" and level(id) >= 3 and int(counts[id]) % 10 == 0:
		rage = 4.0
		notify(game, "狂暴！")
	if id == "broker":
		game.stamina = minf(float(game.settings.stamina_max), game.stamina + (level(id) - 1) * 3.0)
		if level("tax") > 0 and game.earnings_multiplier > 1.0:
			game.score += 5
			notify(game, "资本家协同 +¥5")
	if int(counts[id]) >= int(goals.back()) and not final_paid.has(id):
		final_paid[id] = true
		if id == "hunter" or id == "broker":
			game.score += 40
			notify(game, "成长任务完成 +¥40")


func tick(delta: float, game) -> void:
	rage = maxf(0.0, rage - delta)
	for i in range(branch_flash.size()):
		branch_flash[i] = maxf(0.0, branch_flash[i] - delta)
	for e in effects:
		e.life -= delta
	effects = effects.filter(func(e): return e.life > 0.0)
	if level("tax") > 0:
		tax_timer += delta
		while tax_timer >= 30.0:
			tax_timer -= 30.0
			game.bills.append(
				{
					"name": "贪婪税",
					"amount": 20,
					"due": game.format_game_date(game.game_day + 3),
					"due_day": game.game_day + 3
				}
			)
			game.sort_bills()
			notify(game, "新增账单：贪婪税 ¥20")


func notify(game, message: String) -> void:
	game.popups.append({"position": Vector2(640, 180), "life": 1.5, "text": message})
	game.get_node("/root/Sound").play("card")


func after_hit(origin: Dictionary, _point: Vector2, game) -> void:
	effective_hits += 1
	var blast := level("heavy") >= 3 and effective_hits % 3 == 0
	if not blast and (origin.hp > 0 or level("chain") == 0):
		return
	var frontier: Array = [origin]
	var visited: Array = [origin]
	var budget := 8
	while not frontier.is_empty() and budget > 0:
		var source: Dictionary = frontier.pop_front()
		var candidates: Array = []
		for pig in game.pigs:
			if (
				pig.hp > 0
				and not visited.has(pig)
				and Vector2(pig.position).distance_to(source.position) <= 230.0
			):
				candidates.append(pig)
		candidates.sort_custom(
			func(a, b):
				return (
					Vector2(a.position).distance_squared_to(source.position)
					< Vector2(b.position).distance_squared_to(source.position)
				)
		)
		var limit := 8 if blast else (2 if level("chain") >= 2 else 1)
		for target in candidates.slice(0, mini(limit, budget)):
			visited.append(target)
			budget -= 1
			target.hp -= 2 if blast and level("heavy") >= 4 else 1
			target.flash = 0.14
			effects.append({"from": source.position, "to": target.position, "life": 0.3})
			if target.hp <= 0:
				game.settle_card_break(target, true)
				if level("chain") >= 3:
					frontier.append(target)
		blast = false


func draw_effects(game) -> void:
	for e in effects:
		game.draw_line(e.from, e.to, Color("#ffd166", minf(1.0, float(e.life) / 0.3)), 3.0)


func draw_status(game) -> void:
	if not panel_open:
		return
	game.draw_rect(Rect2(0, 0, 1280, 800), Color(0.02, 0.02, 0.02, 0.90))
	game.text_at("本局卡牌 · 已暂停", Vector2(150, 110), 26)
	game.button(game.BUILD_BUTTON, "返回游戏 [C]")
	var entries: Array[Dictionary] = []
	for id in levels:
		var d: Array = DEFINITIONS[id]
		var label := String(d[0]) + " Lv." + str(level(id))
		if GOALS.has(id):
			var goals: Array = GOALS[id]
			label += (
				"   "
				+ str(counts.get(id, 0))
				+ "/"
				+ str(goals[mini(level(id) - 1, goals.size() - 1)])
			)
		entries.append({"label": label, "desc": String(d[2][level(id) - 1])})
	for id in base_cards:
		var card: Dictionary = base_cards[id]
		var count := int(card["count"])
		var tag := "" if count <= 1 else " ×" + str(count)
		entries.append({"label": String(card["name"]) + tag, "desc": String(card["desc"])})
	var rows := ceili(entries.size() / 2.0)
	var row_h := clampf(520.0 / float(maxi(1, rows)), 40.0, 62.0)
	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		var column_x := 150 + (i % 2) * 495
		var row_y := int(i / 2.0) * row_h
		game.text_at(String(entry.label), Vector2(column_x, 160 + row_y), 19, Color("#ffd166"))
		game.text_at(String(entry.desc), Vector2(column_x, 183 + row_y), 15)
	if entries.is_empty():
		game.text_at("尚未获得成长卡", Vector2(180, 170), 20)
