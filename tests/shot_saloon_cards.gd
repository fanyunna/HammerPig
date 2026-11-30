extends SceneTree
var game

func _initialize() -> void:
	run.call_deferred()

func snap(file: String) -> void:
	for i in range(5):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("user://" + file)
	print("SAVED ", OS.get_user_data_dir() + "/" + file)

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.intro_open = false
	game.help_open = false
	Input.warp_mouse(Vector2(30,780))
	game.tutorial_step = 4
	game.set_process(false)
	game.phase = "card"
	game.card_type = "reward"
	game.card_offers.assign([
		{"id":"heavy","name":"重锤改造 Lv.3","desc":"进化\n每第三次有效命中触发范围爆破\n下级：爆破伤害 +1，击碎额外 ¥5","icon":"↑","color":"#e8836b"},
		{"id":"overdrive","name":"过载引擎 Lv.1","desc":"代价\n锤击冷却缩短 20%\n每次挥锤额外消耗 1 点体力","icon":"!","color":"#75c7b2"},
		{"id":"broker","name":"债务操盘手 Lv.1","desc":"任务\n成功偿还账单，自动成长\n还清 1 / 2 / 3 / 5 张解锁奖励","icon":"↑","color":"#9ec9ff"}
	])
	game.card_pop = 1.0
	game.card_ui.hover.assign([0.0,1.0,0.0])
	for i in range(9):
		game.card_pop = i * 0.07
		game.card_ui.hover.assign([0.0,0.0,0.0])
		game.queue_redraw()
		await snap("saloon-deal-%02d.png" % i)
	game.card_pop = 1.0
	game.card_ui.hover.assign([0.0,1.0,0.0])
	game.queue_redraw()
	await snap("saloon-upgrades.png")
	Input.warp_mouse(game.card_ui.choice_rect(game.UPGRADE_CARD_RECTS[1],1,1.0).get_center())
	await process_frame
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game._unhandled_input(click)
	if game.phase != "playing":
		push_error("Rendered card click failed")
		quit(1)
		return
	game.card_ui.receipt_age = 0.12
	game.queue_redraw()
	await snap("saloon-selection.png")
	Input.warp_mouse(Vector2(30,780))
	game.phase = "playing"
	game.score = 620
	game.shop.shop_open = true
	game.shop.shop_tab = 2
	game.shop.ui_age = 1.0
	game.shop.queue_redraw()
	game.queue_redraw()
	await snap("saloon-skills.png")
	game.shop.shop_open = false
	game.shop.backpack_open = true
	game.shop.backpack.assign([game.shop._make_skill("hourglass"),game.shop._make_skill("abacus")])
	game.shop.quickbar[0] = game.shop._make_skill("hourglass")
	game.shop.quickbar[0].cd = 6.0
	game.shop.queue_redraw()
	await snap("saloon-backpack.png")
	game.queue_free()
	await process_frame
	quit()
