extends SceneTree

var failures := 0
var checks := 0
var game

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
	else:
		print("PASS: ", label)

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.intro_open = false
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	check(game.score == 0, "fresh balance")
	check(game.pigs.size() > 0, "table has pigs")
	check(game.stamina > 0, "fresh stamina")
	if game.pigs.size() > 0:
		var pig: Dictionary = game.pigs[0]
		var hp := float(pig.hp)
		game.cooldown = 0.0
		game.strike(game.pig_visual_center(pig))
		check(float(pig.hp) < hp, "direct strike damages targeted pig")

	# --- 技能树：金币购买永久属性、跨局保留、效果接入 ---
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	game.score = 1000
	var before_lv: int = game.legacy_level("grip")
	var before_cash: int = int(game.score)
	var bought: bool = game.legacy_buy("grip")
	check(bought, "skill tree: buy grip with coins")
	check(game.legacy_level("grip") == before_lv + 1, "skill tree: level increased")
	check(int(game.score) < before_cash, "skill tree: coins deducted")
	check(game.legacy_next_cost("grip") > 0, "skill tree: next cost scales")
	check(game.SkillTreeV2.BRANCH_NAMES.size() > 0, "skill tree: branches defined")
	check(game.SkillTreeV2.bonus_preview("grip", 1, false).length() > 0, "skill tree: bonus preview")
	game.legacy_buy("force") # reach 的前置：force 等级 1
	var reach_before: float = game.hammer_reach_multiplier
	check(game.legacy_buy("reach"), "skill tree: buy reach after prerequisite")
	check(game.hammer_reach_multiplier > reach_before, "skill tree: reach effect applies")
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	check(game.legacy_level("grip") >= before_lv + 1, "skill tree: persists across runs")

	# --- 账单 ---
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	if game.bills.size() > 0:
		game.score = game.bill_pay_amount(0) + 20
		var balance := int(game.score)
		var due := int(game.bill_pay_amount(0))
		var count := int(game.bills.size())
		game.pay_bill(0)
		check(game.score == balance - due, "bill payment deducts the amount")
		check(game.bills.size() == count - 1, "paid bill removed")
		check(game.phase == "card", "payment offers an upgrade")

	# --- 体力耗尽跨天 ---
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	game.end_round_exhausted()
	check(game.phase == "day_end", "exhaustion ends the day")
	game.start_next_day()
	check(game.phase == "playing" and game.stamina > 0, "rest starts next day")
	print("CHECKS ", checks, " FAILURES ", failures)
	quit(1 if failures else 0)
