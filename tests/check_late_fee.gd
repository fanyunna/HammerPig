extends SceneTree
## 逾期滞纳金规则测试：逾期 1 天还双倍，2 天还三倍，每多拖一天再涨一倍（本金 × 逾期天数）。

const BillManagerScript := preload("res://scripts/bill_manager.gd")

var failures := 0
var checks := 0
var game

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)
	else:
		print("PASS: ", label)

func reset_to(amount: int, due_in_days: int) -> Dictionary:
	game.reset_game()
	game.intro_open = false
	game.story_active = false
	game.phase = "playing"
	game.bill_notice_open = false
	game.bill_notice_tag = ""
	game.bills.clear()
	var b := {"name": "测试账单", "amount": amount, "no": "9001",
		"due": "测试日", "due_day": game.game_day + due_in_days, "overdue": false}
	game.bills.append(b)
	game.unissued_bills.clear()
	game.bills_fx.sync(game.bills)
	return b

func fee_children_of(tag: String) -> Array:
	var out: Array = []
	for b in game.bills:
		if String(b.get("source", "")) == tag and String(b.get("fee_kind", "")) == "calendar_late":
			out.append(b)
	return out

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame

	# ---------- 未逾期：照原价 ----------
	var bill := reset_to(100, 2)
	check(game.bill_pay_amount(0) == 100, "bill before due date costs face value")
	check(game.bill_overdue_days(bill) == 0, "not overdue yet = 0 days")

	# ---------- 逾期 1 天：双倍 ----------
	bill = reset_to(100, 1)
	var tag := String(BillManagerScript.tag_of(bill))
	game.advance_calendar(true)
	check(bool(bill.overdue), "bill is stamped overdue when its due day arrives")
	check(game.bill_overdue_days(bill) == 1, "overdue day 1 counts as 1 day")
	var idx: int = game.bills.find(bill)
	check(game.bill_pay_amount(idx) == 200, "1 day overdue = 2x principal (100 -> 200)")
	var fees := fee_children_of(tag)
	check(fees.size() == 1 and int(fees[0].amount) == 100, "one late-fee paper worth 1x principal is attached")
	check(int(fees[0].get("fee_days", 0)) == 1, "late-fee paper records 1 overdue day")
	check(game.bill_pay_amount(game.bills.find(fees[0])) == 100, "late-fee paper itself is not double-counted")
	var count_after_day1: int = game.bills.size()

	# ---------- 逾期 2 天：三倍 ----------
	game.resolve_bill_notice(false) # 关掉新账单通知，才能继续推进日历
	game.advance_calendar(true)
	check(game.bill_overdue_days(bill) == 2, "next day counts as 2 overdue days")
	idx = game.bills.find(bill)
	check(game.bill_pay_amount(idx) == 300, "2 days overdue = 3x principal (100 -> 300)")
	fees = fee_children_of(tag)
	check(fees.size() == 1, "still exactly one late-fee paper (updated in place, not duplicated)")
	check(int(fees[0].amount) == 200, "late-fee paper grows to 2x principal")
	check(int(fees[0].get("fee_days", 0)) == 2, "late-fee paper records 2 overdue days")
	check(game.bills.size() == count_after_day1 + 1, "only the new daily bill is added")

	# ---------- 逾期 3 天：四倍 ----------
	game.advance_calendar(true)
	check(game.bill_overdue_days(bill) == 3, "third day counts as 3 overdue days")
	idx = game.bills.find(bill)
	check(game.bill_pay_amount(idx) == 400, "3 days overdue = 4x principal (100 -> 400)")
	check(int(fee_children_of(tag)[0].amount) == 300, "late-fee paper grows to 3x principal")

	# ---------- 还款时本金与滞纳金一起结清 ----------
	game.phase = "playing"
	game.score = 400
	var bills_before_pay: int = game.bills.size()
	game.pay_bill(idx)
	check(game.score == 0, "paying an overdue bill charges the multiplied total")
	check(game.bills.size() == bills_before_pay - 2, "paying removes principal and its late-fee paper together")
	check(fee_children_of(tag).is_empty(), "no orphan late-fee paper left behind")

	# ---------- 暂缓通知 = 当场逾期，同样是双倍 ----------
	bill = reset_to(80, 0)
	tag = String(BillManagerScript.tag_of(bill))
	game.bill_notice_open = true
	game.bill_notice_tag = tag
	game.resolve_bill_notice(false)
	check(bool(bill.overdue) and game.bill_overdue_days(bill) == 1, "deferring a due notice marks it overdue day 1")
	check(game.bill_pay_amount(game.bills.find(bill)) == 160, "deferred bill is immediately doubled (80 -> 160)")

	# ---------- 被直接盖成逾期的账单（躲债失败等）也走同一套规则 ----------
	bill = reset_to(60, 5)
	bill["overdue"] = true # 模拟非日历路径直接盖逾期章，没有 overdue_since
	game.mark_bill_overdue(bill)
	check(game.bill_overdue_days(bill) == 1, "directly stamped bill starts at overdue day 1")
	check(game.bill_pay_amount(game.bills.find(bill)) == 120, "directly stamped overdue bill is doubled")
	game.advance_calendar(true)
	check(game.bill_overdue_days(bill) == 2, "directly stamped bill keeps escalating each day")
	check(game.bill_pay_amount(game.bills.find(bill)) == 180, "and reaches 3x on its second overdue day")

	# ---------- 甩掉房东：撤销逾期章时滞纳金一并作废 ----------
	bill = reset_to(50, 0)
	tag = String(BillManagerScript.tag_of(bill))
	game.advance_calendar(true)
	check(int(fee_children_of(tag).size()) == 1, "setup: overdue rent has a late-fee paper")
	bill["overdue"] = false
	bill.erase("overdue_since")
	game._remove_bill_late_fee(tag)
	check(fee_children_of(tag).is_empty(), "clearing the overdue stamp removes its late-fee paper")
	check(game.bill_pay_amount(game.bills.find(bill)) == 50, "rent bill returns to face value")

	# ---------- 考核失败绑定账单：走统一规则（双倍），不再额外叠固定罚单 ----------
	bill = reset_to(40, 5)
	tag = String(BillManagerScript.tag_of(bill))
	game.score = 500
	game.bills_fx.sync(game.bills)
	game.challenge_bill_tag = tag
	game.challenge_rest_t = 0.0
	game.finish_challenge(false)
	check(bool(bill.overdue) and game.bill_overdue_days(bill) == 1, "failed due-date challenge marks the bill overdue day 1")
	check(game.bill_pay_amount(game.bills.find(bill)) == 80, "failed challenge bill is doubled by the shared late-fee rule")
	var penalty_papers := 0
	for b in game.bills:
		if String(b.get("name", "")) == "考核逾期滞纳金":
			penalty_papers += 1
	check(penalty_papers == 0, "no extra fixed penalty bill stacked on the bound bill")

	print("CHECKS ", checks, " FAILURES ", failures)
	quit(failures)
