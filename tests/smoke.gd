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
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	game.score = game.gamble_threshold() - 1
	game.open_gamble_bet()
	check(game.gamble_state == "none", "bet locked below threshold")
	game.score = game.gamble_threshold()
	game.open_gamble_bet()
	check(game.gamble_state == "bet", "manual betting opens")
	game._cancel_gamble_bet()
	check(game.gamble_state == "none" and game.gamble_round == 0, "cancel permits another visit")
	game.open_gamble_bet()
	game._set_gamble_bet(game.score)
	game._confirm_gamble_bet()
	check(game.gamble_state == "ready", "confirmed bet puts coin on table")
	game.gamble_t = 1.0
	game.start_gamble()
	check(game.gamble_state == "strike", "coin responds to hammer")
	game.gamble_heads = true
	var before := int(game.score)
	game.resolve_gamble()
	check(game.score == before * 2, "full stake doubles on heads")
	# 命运金币门槛逐次叠加：50 → 200 → 400
	check(game.gamble_threshold() == 200, "threshold escalates to 200 after first gamble")
	game.gamble_state = "none"
	game.score = 199
	game.open_gamble_bet()
	check(game.gamble_state == "none", "second gamble locked below 200")
	game.score = 200
	game.open_gamble_bet()
	check(game.gamble_state == "bet", "second gamble opens at 200")
	game._cancel_gamble_bet()
	game._set_gamble_bet(200)
	game._confirm_gamble_bet()
	game.gamble_t = 1.0
	game.start_gamble()
	game.gamble_heads = true
	game.resolve_gamble()
	check(game.gamble_threshold() == 400, "threshold escalates to 400 after second gamble")
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	game.score = game.gamble_threshold()
	game.open_gamble_bet()
	game._set_gamble_bet(game.score)
	game._confirm_gamble_bet()
	game.gamble_t = 1.0
	game.start_gamble()
	game.gamble_heads = false
	game.resolve_gamble()
	check(game.score == 0, "full stake lost on tails")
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
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	game.end_round_exhausted()
	check(game.phase == "day_end", "exhaustion ends the day")
	game.start_next_day()
	check(game.phase == "playing" and game.stamina > 0, "rest starts next day")
	print("CHECKS ", checks, " FAILURES ", failures)
	quit(1 if failures else 0)
