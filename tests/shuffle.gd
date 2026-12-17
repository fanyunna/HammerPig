extends SceneTree
## 猪猪洗牌（Piggy Shuffle）回归测试：三只绿猪、下注、选目标、三轮换位、猜中/猜错结算、里程碑触发。
var game
var checks := 0

var de

func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error("FAIL: " + message)
		quit(1)
		assert(ok, message)
	checks += 1
	print("PASS: ", message)


func _open() -> void:
	de._open("shuffle")
	de.grace_t = 0.0 # 测试不等入场缓冲


func _run_swaps() -> void:
	# 直接跑满三轮换位，再推进一次计时让状态切到 pick。
	for i in range(de.SHUFFLE_ROUNDS * de.SHUFFLE_SWAPS_PER_ROUND):
		de._shuffle_swap()
	de._shuffle_tick(1.0)


func _slot_of(pig_id: int) -> int:
	for i in range(de.SHUFFLE_PIG_COUNT):
		if de.shuffle_slot_of_pig[i] == pig_id:
			return i
	return -1


func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	game.tutorial_step = 99
	game.bill_notice_open = false
	game.day_events.active = ""
	game.paid_stamp_elapsed = -1.0
	game.settings["piggy_shuffle_enabled"] = true
	game.settings["random_day_events_enabled"] = false
	de = game.day_events
	de.reset_run()

	# —— 开桌：先下注，钱从余额扣 ——
	game.score = 500
	var before: int = int(game.score)
	_open()
	check(de.active == "shuffle" and de.shuffle_state == "bet", "shuffle opens in bet phase")
	check(int(game.score) == before, "opening the table deducts nothing")
	de.handle_click(Vector2(de.SHUFFLE_BET_RECTS[1].get_center()))
	check(de.shuffle_bet == 50 and de.shuffle_state == "place", "choosing ¥50 moves to pig placement")
	check(int(game.score) == before - 50, "the wager leaves the wallet immediately")

	# —— 三只都是绿猪，外观不区分目标；点第 0 只放钱，它成为记忆目标 ——
	var types: Array = de._shuffle_types()
	check(types.size() == 3, "exactly three pigs take part in the shuffle")
	var all_green := true
	for t in types:
		if String(Dictionary(t).get("id", "")) != "green":
			all_green = false
	check(all_green, "all three pigs are the sunglasses-green model")
	de.handle_click(Vector2(de.SHUFFLE_SLOTS[0]))
	check(de.shuffle_target_pig == 0 and de.shuffle_state == "watch", "the clicked pig becomes the target")
	check(de.shuffle_slot_of_pig[0] == 0, "the target starts in slot 0")

	# —— 三轮换位：12 次交换后停住，等玩家指认 ——
	_run_swaps()
	check(de.shuffle_swaps_done == de.SHUFFLE_ROUNDS * de.SHUFFLE_SWAPS_PER_ROUND,
		"three rounds of swaps run before the reveal")
	check(de.shuffle_state == "pick", "the pigs stop and wait for the player's pick")
	var target_slot := _slot_of(0)
	check(target_slot >= 0, "the target pig is still on the table after shuffling")

	# —— 猜中：返还两倍（本金已扣，净赚一倍）——
	var before_win: int = int(game.score)
	de.handle_click(Vector2(de.shuffle_pig_pos[0] + Vector2(0, 24)))
	check(de.shuffle_win and de.shuffle_state == "result", "picking the target wins")
	check(int(game.score) == before_win + 100, "a ¥50 win pays ¥100 back")
	de.handle_key(KEY_SPACE)
	check(not de.is_open(), "the result can be confirmed away")

	# —— 猜错：不再返钱，本金已经没了 ——
	game.score = 500
	before = int(game.score)
	_open()
	de.handle_click(Vector2(de.SHUFFLE_BET_RECTS[0].get_center()))
	check(de.shuffle_bet == 10 and int(game.score) == before - 10, "the ¥10 tier works too")
	de.handle_click(Vector2(de.SHUFFLE_SLOTS[2]))
	_run_swaps()
	# 目标现在是 2 号猪：点 1 号猪的当前位置必错。
	# 注意 shuffle_pig_pos 按猪 id 索引（不是槽位号），拿槽位号当下标会随机点到目标。
	de.handle_click(Vector2(de.shuffle_pig_pos[1] + Vector2(0, 24)))
	check(not de.shuffle_win and de.shuffle_state == "result", "picking a decoy loses")
	check(int(game.score) == before - 10, "a loss pays nothing back")
	de.handle_key(KEY_SPACE)

	# —— 余额不足：按钮不该扣钱也不该开赌 ——
	game.score = 5
	_open()
	de.handle_click(Vector2(de.SHUFFLE_BET_RECTS[2].get_center()))
	check(de.shuffle_state == "bet" and int(game.score) == 5, "an unaffordable bet is rejected")
	de.handle_key(KEY_SPACE)

	# —— 里程碑：第 8 天跨过时先预警，再开桌 ——
	game.score = 500
	game.phase = "playing"
	de.reset_run()
	de.gap_t = 0.0
	game.game_day = 7
	de.reset_run() # 锚点跟着当前天数走
	game.game_day = 8 # 跨到第 8 天
	de._schedule_check()
	check(de.warn_id == "shuffle" and de.active == "", "day 8 queues a shuffle warning first")
	de._process(de.WARN_SECONDS + 0.05)
	check(de.active == "shuffle" and de.shuffle_state == "bet", "the warning opens the shuffle table")

	print("RESULT: ", checks, " checks passed")
	quit()
