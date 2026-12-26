extends SceneTree
## 技能树（技能书）全节点落实测试：
## 每个节点都走真实的 legacy_buy() 购买路径，再验证它在游戏里的实际效果，
## 而不是只检查数据表或变量名。

var failures := 0
var checks := 0
var game
var bought_ids := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)
	else:
		print("PASS: ", label)

func approx(a: float, b: float, eps := 0.011) -> bool:
	return absf(a - b) <= eps

func test_type() -> Dictionary:
	return {"id": "test", "label": "测试猪", "weight": 100, "hp": 10, "value": 100,
		"speed": 0.0, "scale": 1.0, "flee": 0.0}

## 重置到干净的一局：只保留指定的技能树等级
func fresh(meta: Dictionary = {}) -> void:
	game.meta_shop = meta.duplicate(true)
	game.meta_unlocked.clear()
	game.settings["pig_types"] = [test_type()]
	game.settings["pig_coin_drops"] = {}
	game.reset_game()
	game.intro_open = false
	game.story_active = false
	game.shop_open = false
	game.bill_open = false
	game.bill_detail = -1
	game.bill_notice_open = false
	game.bill_review_active = false
	game.paid_stamp_elapsed = -1.0
	game.tutorial_step = 4
	game.tutorial_done = true
	game.phase = "playing"
	game.gamble_state = "none"
	game.hit_stop = 0.0
	game.stun_t = 0.0
	game.cooldown = 0.0
	game.swing = 0.0
	game.swing_queue.clear()
	game.pending_strike = {}
	game.pending_challenge = {}
	game.challenge_count = 0
	game.bill_data["challenge_max_per_run"] = 0
	game.settings["crit_base_chance"] = 0.0
	game.settings["crit_per_combo"] = 0.0
	game.settings["crit_max_chance"] = 0.0
	if game.build != null:
		game.build.panel_open = false
	if game.shop != null:
		game.shop.current_hammer_id = "iron"
	var shop_layer: Node = game.get_node_or_null("ShopLayer")
	if shop_layer != null and shop_layer.has_method("close_panel"):
		shop_layer.call("close_panel")

## 走真实购买入口；返回是否买成功，并核对扣款
func purchase(id: String) -> bool:
	var cost: int = int(game.legacy_next_cost(id))
	if cost < 0:
		return false
	game.score = cost + 100
	var before: int = int(game.score)
	var ok: bool = game.legacy_buy(id)
	if ok:
		bought_ids[id] = true
	check(ok, "legacy_buy(" + id + ") accepted")
	check(game.score == before - cost, id + " charges listed price " + str(cost))
	return ok

## 摆一只可控的测试猪：其余猪先清空，避免干扰判定
func prep_pig(value: int, hp: int, id := "test") -> Dictionary:
	for i in range(1, game.pigs.size()):
		game.pigs[i]["hp"] = 0
		game.pigs[i]["respawn"] = 0.0
	var pig: Dictionary = game.pigs[0]
	pig["type"] = {"id": id, "label": "测试猪", "weight": 100, "hp": hp, "value": value,
		"speed": 0.0, "scale": 1.0, "flee": 0.0}
	pig["max_hp"] = hp
	pig["hp"] = hp
	pig["respawn"] = 0.0
	pig["flash"] = 0.0
	pig["hop"] = 0.0
	pig["velocity"] = Vector2.ZERO
	game.combo_count = 0
	game.combo_timer = 0.0
	game.cooldown = 0.0
	game.hit_stop = 0.0
	game.stamina = 60.0
	game.score = 0
	return pig

func clear_pigs() -> void:
	for p in game.pigs:
		p["hp"] = 0
		p["respawn"] = 0.0

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame

	# ---------- 购买规则 ----------
	fresh()
	check(game.legacy_next_cost("heavy") == -1, "locked skill reports no price")
	game.score = 9999
	check(not game.legacy_buy("heavy") and game.legacy_level("heavy") == 0,
		"locked skill cannot be bought before prerequisites")
	check(game.legacy_next_cost("watch") == 20, "watch Lv1 costs 20")
	game.score = 19
	check(not game.legacy_buy("watch") and game.score == 19,
		"insufficient coins rejected without charging")

	# ---------- watch / capital：开局资金 ----------
	fresh()
	check(purchase("watch"), "watch Lv1 bought")
	fresh({"watch": 1})
	check(game.score == 20, "watch Lv1 adds ¥20 starting cash")
	fresh({"watch": 2})
	check(purchase("capital"), "capital Lv1 bought after watch Lv2")
	fresh({"watch": 2, "capital": 1})
	check(game.score == 75, "watch Lv2 + capital Lv1 give ¥40 + ¥35 starting cash")

	# ---------- grip：体力上限 ----------
	fresh()
	check(purchase("grip"), "grip Lv1 bought")
	check(approx(float(game.settings["stamina_max"]), game.base_stamina_max + 12.0, 0.01),
		"grip raises stamina cap by 12 immediately in-run")
	check(approx(game.stamina, game.base_stamina_max + 12.0, 0.01),
		"grip also tops up current stamina by 12")
	fresh({"grip": 1})
	check(approx(float(game.settings["stamina_max"]), game.base_stamina_max, 0.01),
		"grip new run starts from base cap until first rest")
	check(approx(game.deferred_grip_bonus, 12.0, 0.01),
		"grip defers +12 bonus to the first rest")
	game.phase = "day_end"
	game.start_next_day()
	check(approx(float(game.settings["stamina_max"]), game.base_stamina_max + 12.0, 0.01),
		"grip bonus lands after resting")

	# ---------- flask：体力回复 ----------
	fresh({"grip": 1})
	check(purchase("flask"), "flask Lv1 bought")
	check(approx(float(game.settings["stamina_regen_per_second"]), 0.12, 0.001),
		"flask adds +0.12 stamina regen per second immediately")
	fresh({"grip": 1, "flask": 1})
	check(approx(float(game.settings["stamina_regen_per_second"]), 0.12, 0.001),
		"flask regen persists into the next run")

	# ---------- caffeine：体力消耗速度 ----------
	fresh({"grip": 1})
	var base_decay: float = float(game.base_stamina_decay)
	check(purchase("caffeine"), "caffeine Lv1 bought")
	check(approx(float(game.settings["stamina_decay_per_second"]), base_decay * 0.95, 0.001),
		"caffeine cuts stamina decay by 5% immediately")
	fresh({"grip": 1, "caffeine": 2})
	check(approx(float(game.settings["stamina_decay_per_second"]), base_decay * 0.90, 0.001),
		"caffeine Lv2 (-10% decay) persists into the next run")

	# ---------- reserve：低体力自然消耗 ----------
	fresh({"grip": 1, "caffeine": 2})
	check(purchase("reserve"), "reserve Lv1 bought")
	fresh({"grip": 1, "caffeine": 2, "reserve": 1})
	var decay_per_sec: float = base_decay * 0.90
	game.phase = "playing"
	game.score = 0
	game.earned_total = 0
	game.cooldown = 999.0
	game.stamina = 20.0
	var before_low: float = game.stamina
	game._process(0.2)
	check(approx(before_low - game.stamina, decay_per_sec * 0.90 * 0.2, 0.012),
		"reserve cuts low-stamina decay by 10% per level (real _process)")
	game.cooldown = 999.0
	game.stamina = 80.0
	game.hit_stop = 0.0
	var before_high: float = game.stamina
	game._process(0.2)
	check(approx(before_high - game.stamina, decay_per_sec * 0.2, 0.012),
		"reserve does not apply above 30% stamina")

	# ---------- breath：有效命中回体力 ----------
	fresh({"grip": 1, "flask": 2})
	check(purchase("breath"), "breath Lv1 bought")
	var pig := prep_pig(100, 10)
	game.stamina = 50.0
	game.cooldown = 0.0
	var cost: float = game.swing_stamina_cost()
	var refund_base: float = float(game.settings.get("stamina_hit_refund", 0.0))
	game.strike(game.pig_visual_center(pig), 1.0)
	var expected_breath: float = minf(float(game.settings["stamina_max"]),
		50.0 - cost + refund_base + 0.5)
	check(int(pig.hp) < 10, "breath test hit landed")
	check(approx(game.stamina, expected_breath, 0.01),
		"breath adds +0.5 stamina on a landed hit")

	# ---------- ring：暴击率 + 粉猪可暴击 ----------
	fresh()
	fresh()
	game.settings["crit_base_chance"] = 1.0
	game.settings["crit_max_chance"] = 1.0
	pig = prep_pig(10, 1, "piggy")
	game.strike(game.pig_visual_center(pig), 1.0)
	check(game.score == 10, "without ring starter pig cannot crit")
	fresh()
	check(purchase("ring"), "ring Lv1 bought")
	game.settings["crit_base_chance"] = 0.06
	game.settings["crit_per_combo"] = 0.0
	game.settings["crit_max_chance"] = 0.30
	check(approx(game.crit_chance(1), 0.075, 0.001), "ring Lv1 adds 1.5% crit chance")
	fresh({"ring": 1})
	game.settings["crit_base_chance"] = 0.06
	game.settings["crit_per_combo"] = 0.0
	game.settings["crit_max_chance"] = 0.30
	check(approx(game.crit_chance(1), 0.075, 0.001), "ring crit persists into the next run")
	game.settings["crit_base_chance"] = 1.0
	game.settings["crit_max_chance"] = 1.0
	pig = prep_pig(10, 1, "piggy")
	game.strike(game.pig_visual_center(pig), 1.0)
	check(game.score == 20, "ring unlocks critical hits on starter pigs")

	# ---------- precision：五连后暴击 ----------
	fresh({"ring": 2})
	game.settings["crit_base_chance"] = 0.06
	game.settings["crit_per_combo"] = 0.015
	game.settings["crit_max_chance"] = 0.30
	var before5: float = game.crit_chance(5)
	var before4: float = game.crit_chance(4)
	check(purchase("precision"), "precision Lv1 bought after ring Lv2")
	check(approx(game.crit_chance(5) - before5, 0.03, 0.001),
		"precision Lv1 adds 3% crit chance at 5+ combo")
	check(approx(game.crit_chance(4), before4, 0.001),
		"precision leaves 4-combo crit chance unchanged")

	# ---------- force：基础伤害 ----------
	fresh()
	check(purchase("force"), "force Lv1 bought")
	check(game.hammer_damage_bonus == 1, "force raises hammer damage bonus immediately")
	pig = prep_pig(100, 10)
	game.strike(game.pig_visual_center(pig), 1.0)
	check(int(pig.hp) == 8, "force Lv1 turns a 1-damage tap into 2 (10 -> 8 hp)")

	# ---------- heavy：蓄满伤害 ----------
	fresh({"force": 2})
	check(purchase("heavy"), "heavy Lv1 bought after force Lv2")
	pig = prep_pig(100, 20)
	game.strike(game.pig_visual_center(pig), 1.5)
	check(int(pig.hp) == 15, "heavy Lv1 adds +1 to a full-charge hit (5 total damage)")

	# ---------- aim：命中中心加伤 ----------
	fresh({"combo_window": 1, "steady": 2})
	check(purchase("aim"), "aim Lv1 bought after steady Lv2")
	pig = prep_pig(100, 10)
	game.strike(game.pig_visual_center(pig), 1.0)
	check(int(pig.hp) == 8, "aim Lv1 adds +1 when hitting within 0.4 of center")
	pig = prep_pig(100, 10)
	var ext: Vector2 = game.pig_hit_extents(pig)
	var center: Vector2 = game.pig_visual_center(pig)
	game.strike(center + Vector2(ext.x * 0.65, 0.0), 1.0)
	check(int(pig.hp) == 9, "off-center hit (> 0.4) gets no aim bonus")

	# ---------- wrist / rhythm：冷却 ----------
	fresh({"force": 1})
	check(purchase("wrist"), "wrist Lv1 bought after force Lv1")
	clear_pigs()
	game.cooldown = 0.0
	game.stamina = 100.0
	game.strike(Vector2(20, 20), 1.0)
	var expected_wrist: float = (game.SWING_TIME + game.build.cooldown(game) * (1.0 - 0.04)) \
		* game.hammer_cooldown_mul()
	check(approx(game.cooldown, expected_wrist, 0.002), "wrist Lv1 cuts swing cooldown by 4%")

	fresh({"force": 1, "wrist": 2})
	check(purchase("rhythm"), "rhythm Lv1 bought after wrist Lv2")
	clear_pigs()
	game.cooldown = 0.0
	game.stamina = 100.0
	game.combo_count = 3
	game.combo_timer = 1.0
	game.strike(Vector2(20, 20), 1.0)
	var expected_rhythm: float = (game.SWING_TIME + game.build.cooldown(game) \
		* (1.0 - 0.08) * (1.0 - 0.06)) * game.hammer_cooldown_mul()
	check(approx(game.cooldown, expected_rhythm, 0.002),
		"rhythm Lv1 cuts cooldown by 6% at 3+ combo")

	# ---------- reach：打击范围 ----------
	fresh({"force": 1})
	pig = prep_pig(100, 10)
	var ext_before: Vector2 = game.pig_hit_extents(pig)
	check(purchase("reach"), "reach Lv1 bought after force Lv1")
	var ext_after: Vector2 = game.pig_hit_extents(pig)
	check(approx((ext_after.x - 10.0) / (ext_before.x - 10.0), 1.05, 0.001),
		"reach Lv1 expands hit extents by 5%")
	fresh({"force": 1, "reach": 1})
	var ext_persist: Vector2 = game.pig_hit_extents(game.pigs[0])
	check(approx(ext_persist.x - 10.0, (ext_before.x - 10.0) * 1.05, 0.01),
		"reach range bonus persists into the next run")

	# ---------- abacus：收益加成 ----------
	fresh({"watch": 1})
	check(purchase("abacus"), "abacus Lv1 bought")
	pig = prep_pig(100, 1)
	game.strike(game.pig_visual_center(pig), 1.0)
	check(game.score == 106, "abacus Lv1 raises pig payout by 6% (100 -> 106)")
	fresh({"abacus": 1})
	check(approx(game.earnings_multiplier, 1.06, 0.001),
		"abacus earnings bonus persists into the next run")

	# ---------- salvage：碎瓷回收 ----------
	fresh({"watch": 1, "abacus": 1})
	check(purchase("salvage"), "salvage Lv1 bought after abacus Lv1")
	pig = prep_pig(100, 1)
	game.strike(game.pig_visual_center(pig), 1.0)
	check(game.score == 108, "salvage Lv1 adds +¥2 on a positive break (106 + 2)")

	# ---------- rebate：还款返现 ----------
	fresh({"watch": 1, "abacus": 2})
	check(purchase("rebate"), "rebate Lv1 bought after abacus Lv2")
	game.bills.clear()
	game.bills.append({"name": "测试账单", "amount": 100, "no": "T1",
		"due_day": game.game_day + 5, "due": "远期"})
	game.phase = "playing"
	game.score = 500
	game.pay_bill(0)
	check(game.score == 403, "rebate Lv1 refunds 3% of a paid bill (500 - 100 + 3)")
	game.phase = "playing"
	game.paid_stamp_elapsed = -1.0

	# ---------- combo_window：连击保留时间 ----------
	fresh()
	check(purchase("combo_window"), "combo_window Lv1 bought")
	pig = prep_pig(100, 10)
	game.strike(game.pig_visual_center(pig), 1.0)
	var expected_window: float = float(game.settings.get("combo_window", 1.5)) + 0.2
	check(approx(game.combo_timer, expected_window, 0.001),
		"combo_window Lv1 extends combo timer by 0.2s")

	# ---------- combo_income：连击赏金 ----------
	fresh({"watch": 1, "abacus": 2, "rebate": 1})
	pig = prep_pig(100, 1)
	game.combo_count = 2
	game.combo_timer = 1.0
	game.strike(game.pig_visual_center(pig), 1.0)
	var base_combo_gain: int = game.score
	check(base_combo_gain == 116, "baseline 3-combo kill pays 112 + 4 greed")
	check(purchase("combo_income"), "combo_income Lv1 bought after rebate Lv1")
	pig = prep_pig(100, 1)
	game.combo_count = 2
	game.combo_timer = 1.0
	game.strike(game.pig_visual_center(pig), 1.0)
	check(game.score == base_combo_gain + 2,
		"combo_income Lv1 adds +¥1 per combo layer beyond the first")

	# ---------- steady：空挥返还 ----------
	fresh({"combo_window": 1})
	check(purchase("steady"), "steady Lv1 bought after combo_window Lv1")
	clear_pigs()
	game.stamina = 50.0
	game.cooldown = 0.0
	game.strike(Vector2(20, 20), 1.0)
	cost = game.swing_stamina_cost()
	var expected_steady: float = 50.0 - cost - float(game.settings.get("stamina_miss_extra", 0.0)) \
		+ minf(cost, 0.25)
	check(approx(game.stamina, expected_steady, 0.01),
		"steady Lv1 refunds 0.25 stamina on a missed swing")

	# ---------- fortune：意外之财 ----------
	fresh({"ring": 1})
	check(purchase("fortune"), "fortune Lv1 bought after ring Lv1")
	var proc_count := 0
	var bad_value := false
	for i in range(1000):
		var g: int = game.skill_lucky_gain(100)
		if g == 150:
			proc_count += 1
		elif g != 100:
			bad_value = true
	check(not bad_value, "fortune returns only base or +50%")
	check(proc_count > 0, "fortune Lv1 (4%) triggers within 1000 rolls")

	# ---------- rarity：高价值猪权重 ----------
	fresh({"ring": 1, "fortune": 2})
	check(purchase("rarity"), "rarity Lv1 bought after fortune Lv2")
	fresh({"ring": 1, "fortune": 2, "rarity": 3})
	game.unlocked_pig_ids.assign(["cheap", "rich"])
	game.settings["pig_types"] = [
		{"id": "cheap", "label": "便宜猪", "weight": 50, "hp": 1, "value": 10, "speed": 0.0, "scale": 1.0},
		{"id": "rich", "label": "贵猪", "weight": 50, "hp": 1, "value": 100, "speed": 0.0, "scale": 1.0}
	]
	game.score = 0
	seed(20261226)
	var rich_count := 0
	for i in range(6000):
		if String(game.pick_pig_type().get("id", "")) == "rich":
			rich_count += 1
	var ratio := float(rich_count) / 6000.0
	check(ratio > 0.54 and ratio < 0.59,
		"rarity Lv3 boosts high-value pig weight (observed " + String.num(ratio, 3) + ")")

	# ---------- 覆盖率 ----------
	var all_ids := {}
	for item in game.LEGACY_ITEMS:
		all_ids[String(item.id)] = true
	check(bought_ids.size() == all_ids.size(),
		"all " + str(all_ids.size()) + " skill-tree nodes exercised via legacy_buy (got "
		+ str(bought_ids.size()) + ")")
	for id in all_ids:
		check(bought_ids.has(id), "node exercised: " + id)

	print("CHECKS ", checks, " FAILURES ", failures)
	quit(failures)
