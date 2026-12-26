extends SceneTree

## 临时排版复核：真实窗口渲染「还账单」弹窗，输出 1280x800 PNG。
## 运行：godot --path . --script res://tests/shot_bill_review.gd （不要加 --headless）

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
	game.bill_data["income_per_game_day"] = 999999
	game.bills.clear()
	var amounts := [212, 150, 120, 168, 240, 95, 310, 420, 130, 260]
	for i in range(amounts.size()):
		var b: Dictionary = game.make_bill_for_day(i + 1)
		if b.is_empty():
			break
		b["amount"] = amounts[i]
		b["due_day"] = i + 1
		b["overdue"] = i < 4
		game.bills.append(b)
	game.bills_fx.sync(game.bills)
	game.score = 343
	game.phase = "day_end"
	game.day_end_elapsed = 1.2
	game.start_bill_review()
	for i in range(8):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("E:/game/tmp_workspace/bill_review_check.png")
	print("SAVED bill_review_check.png")
	game.score = 10
	game._reset_bill_review()
	game.start_bill_review()
	for i in range(6):
		await process_frame
	var img2: Image = root.get_texture().get_image()
	img2.save_png("E:/game/tmp_workspace/bill_review_summary.png")
	print("SAVED bill_review_summary.png")
	quit(0)
