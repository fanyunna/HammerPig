extends SceneTree

## 临时排版复核：真实窗口渲染存钱罐猪的介绍卡，输出 1280x800 PNG。
## 运行：godot --path . --script res://tests/shot_pig_card.gd （不要加 --headless）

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
	game.score = 800
	var shop_script: Node = game.get_node("ShopLayer")
	shop_script.call("open_panel")
	shop_script.call("_select_tab", 0) # Tab.PIGGY_BANK
	for i in range(4):
		await process_frame
	var btn: Button = shop_script.get_node_or_null("ShopPanel/Pages/PiggyBankPage/BuyPig_blackgold")
	if btn == null:
		print("NO BUY BUTTON")
		quit(1)
		return
	btn.emit_signal("pressed")
	for i in range(12):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("E:/game/tmp_workspace/pig_card_check.png")
	print("SAVED pig_card_check.png card_title=", shop_script.get("_card_title").text,
		" skill=", shop_script.get("_card_skill").text,
		" desc=", shop_script.get("_card_desc").text)
	shop_script.call("_open_pig_card", "wood")
	for i in range(8):
		await process_frame
	var img2: Image = root.get_texture().get_image()
	img2.save_png("E:/game/tmp_workspace/pig_card_wood.png")
	print("SAVED pig_card_wood.png desc=", shop_script.get("_card_desc").text)
	quit(0)
