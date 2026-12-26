extends SceneTree

var game

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.intro_open = false
	game.story_page = 99
	game.story_t = 999.0
	game.reset_game()
	game.intro_open = false
	game.phase = "playing"
	game.bill_data["income_per_game_day"] = 999999
	game.bills.clear()
	var b1: Dictionary = game.make_bill_for_day(1)
	b1["amount"] = 21
	b1["due_day"] = game.game_day + 1
	b1["overdue"] = false
	game.bills.append(b1)
	var b2: Dictionary = game.make_bill_for_day(2)
	b2["amount"] = 88
	b2["due_day"] = game.game_day + 5
	game.bills.append(b2)
	game.sort_bills()
	game.bills_fx.sync(game.bills)
	game.advance_calendar(true) # marks b1 overdue, adds late fee, adds new bill
	game.resolve_bill_notice(false)
	game.sort_bills()
	print("bills after overdue:")
	for i in range(game.bills.size()):
		print(" ", i, " ", game.bills[i])
	game.phase = "playing"
	game.bill_open = true
	for i in range(6):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("E:/game/tmp_workspace/overdue_ledger.png")
	print("SAVED ledger")
	game.bill_open = false
	game.bill_detail = 1 # may be principal index after sort
	# find overdue principal index
	for i in range(game.bills.size()):
		if bool(game.bills[i].get("overdue", false)):
			game.bill_detail = i
			break
	print("detail idx=", game.bill_detail)
	for i in range(6):
		await process_frame
	var img2: Image = root.get_texture().get_image()
	img2.save_png("E:/game/tmp_workspace/overdue_detail.png")
	print("SAVED detail")
	quit(0)
