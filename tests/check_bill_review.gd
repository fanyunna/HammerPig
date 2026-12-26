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

func make_bill(no: String, amount: int, due_day: int, overdue: bool = false) -> Dictionary:
	return {
		"no": no, "name": "测试账单 " + no, "amount": amount,
		"due_day": due_day, "overdue": overdue, "source": "test_" + no,
	}

func setup_bills(score: int, amounts: Array[int], overdue_count: int = 0) -> void:
	game.bills.clear()
	for i in range(amounts.size()):
		var overdue := i < overdue_count
		game.bills.append(make_bill("%03d" % (i + 1), amounts[i], i + 1, overdue))
	game.score = score
	game.phase = "day_end"
	game._reset_bill_review()

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.intro_open = false
	game.reset_game()
	game.intro_open = false

	# 场景 A：余额 ¥343，逾期优先 → 到期日近优先，队列为 212 / 150 / 120 / 400...
	# 212 先还后剩 ¥131：原本排着的 150 自动落回余额不足，接着弹 120。
	setup_bills(343, [212, 150, 120, 400, 500, 600, 700, 800, 900, 1000, 1100, 1200, 1300], 5)
	game.start_bill_review()
	check(game.bill_review_active, "A: review active")
	check(int(game.bill_review_bill.get("amount", 0)) == 212, "A: first affordable bill is 212")
	check(game.bill_review_total == 2, "A: 2 affordable bills at balance 343")
	check(game.bill_review_shown == 1, "A: shown counter starts at 1")
	check(game.bill_review_skipped.size() == 11, "A: 11 unaffordable skipped")
	check(game._bill_review_overdue_skipped_count() == 3, "A: 3 overdue among skipped")
	# 现在支付 212 → 余额 131，150 自动落回余额不足，直接弹 120，不再盲弹 150
	game.resolve_bill_review(true)
	game._return_from_card()
	check(game.score == 131, "A: balance after paying 212")
	check(game.bill_review_active and int(game.bill_review_bill.get("amount", 0)) == 120,
		"A: 150 skipped after paying 212, next is 120")
	check(game.bill_review_skipped.size() == 11 and game.bill_review_shown == 2,
		"A: skipped count kept and progress at 2 / 2")
	check(game.bills.size() == 12, "A: only the paid bill left the list")

	# 场景 B：余额 ¥500，212 / 150 / 120 全可还；付完 212 剩 288 继续弹 150
	setup_bills(500, [212, 150, 120, 400, 500], 5)
	game.start_bill_review()
	check(game.bill_review_total == 3 and int(game.bill_review_bill.get("amount", 0)) == 212,
		"B: 3 affordable bills at balance 500")
	game.resolve_bill_review(true)
	game._return_from_card()
	check(game.bill_review_active and int(game.bill_review_bill.get("amount", 0)) == 150,
		"B: next affordable bill 150 shown after paying 212")
	check(game.bill_review_shown == 2, "B: progress at 2")
	# 「暂缓支付」：不再弹回这张，直接看下一张
	game.resolve_bill_review(false)
	check(game.bill_review_active and int(game.bill_review_bill.get("amount", 0)) == 120,
		"B: defer shows next affordable bill 120")
	check(game.bill_review_done.size() == 2, "B: paid + deferred tracked in done")
	# 一键「全部暂缓」回到结算页，账单都还在
	var before: int = game.bills.size()
	game.resolve_bill_review(false, true)
	check(not game.bill_review_active and game.bills.size() == before,
		"B: defer all returns to day end without removing bills")

	# 场景 C：一张都付不起 → 停在汇总卡，不逐张催；点击/按键一键收尾
	setup_bills(10, [212, 150, 400, 300], 2)
	game.start_bill_review()
	check(game.bill_review_active and game.bill_review_bill.is_empty(), "C: summary card shown")
	check(game.bill_review_skipped.size() == 4 and game._bill_review_overdue_skipped_count() == 2,
		"C: summary counts unaffordable and overdue")
	game.resolve_bill_review(false, true)
	check(not game.bill_review_active, "C: summary dismissed")

	# 场景 D：长按 Esc → 触发全部暂缓（由 _process 驱动）
	setup_bills(500, [212, 150, 400], 3)
	game.paid_stamp_elapsed = -1.0
	game.start_bill_review()
	game.bill_review_esc_hold = 0.0
	for i in range(12):
		game._process(0.06)
	check(not game.bill_review_active and game.bill_review_esc_hold < 0.0,
		"D: long-press Esc triggers defer all")
	check(game.bills.size() == 3, "D: no bills removed by long-press Esc")

	print("CHECKS ", checks, " FAILURES ", failures)
	quit(failures)
