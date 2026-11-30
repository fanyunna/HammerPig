extends SceneTree
var checks := 0
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed = true
		push_error("FAIL: " + message)

func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.intro_open = false
	game.help_open = false
	game.tutorial_step = 4
	game.reset_game()
	game.open_card()
	game.card_type = "reward"
	game.card_offers.assign([
		{"id":"heavy","name":"重锤改造 Lv.1","desc":"进化\n伤害 +1","icon":"↑","color":"#e8836b"},
		{"id":"cash","name":"现金奖励","desc":"即时奖励","icon":"+","color":"#efbc72"},
		{"id":"double","name":"双倍收益","desc":"15 秒双倍","icon":"x2","color":"#ffd166"}
	])
	var rects: Array = game.UPGRADE_CARD_RECTS
	var ui = game.card_ui
	check(ui.choice_rect(rects[0],0,0).position.y > rects[0].position.y, "deal starts below final position")
	check(ui.choice_rect(rects[0],0,0.2).position.y < ui.choice_rect(rects[2],2,0.2).position.y, "deal is staggered")
	check(ui.choice_rect(rects[2],2,1.0) == rects[2], "deal settles on hit target")
	ui.tick(0.2,rects[1].get_center(),rects,true)
	check(ui.hover[1] == 1.0 and ui.hover[0] == 0, "hover eases onto one card")
	check(ui.choice_rect(rects[1],1,1.0).position.y < rects[1].position.y, "hover lifts card")
	var age_before: float = game.elapsed
	var score_before: int = game.score
	ui.tick(0.1,Vector2.ZERO,rects,false)
	check(game.score == score_before and game.elapsed == age_before, "visual clock cannot change gameplay")
	game.card_pop = 1.0
	var key := InputEventKey.new()
	key.keycode = KEY_2
	key.pressed = true
	game._unhandled_input(key)
	check(game.phase == "playing", "number key selects the displayed offer")
	check(game.score == score_before + int(game.settings.reward_card_amount), "selection pays once")
	check(String(ui.receipt.get("id","")) == "cash", "receipt uses the selected offer")
	game.apply_card(1)
	check(game.score == score_before + int(game.settings.reward_card_amount), "repeated input cannot pay twice")
	ui.tick(0.7,Vector2.ZERO,rects,false)
	check(ui.receipt_age >= 0.65, "receipt completes")
	game.reset_game()
	check(ui.receipt.is_empty() and ui.hover[1] == 0.0, "restart clears UI state")
	var shop = game.shop
	shop.try_open_shop()
	shop._set_tab(2)
	check(shop.shop_open and shop.shop_tab == 2, "skills use current third tab")
	check(shop.ui_age == 0, "opening skill tab resets reveal")
	var price := int(shop.data.skill_price)
	game.score = price
	shop.buy_skill(0)
	check(shop.backpack.size() == 1 and game.score == 0, "purchase works with new skin")
	shop.buy_skill(1)
	check(shop.backpack.size() == 1, "insufficient funds still block purchase")
	shop.try_open_backpack()
	check(shop.backpack_open and not shop.shop_open, "backpack still opens")
	check(not game.wheel._hud_visible(), "wheel HUD yields to skill card modal")
	shop.slot_hover[0] = 1.0
	shop.reset_run()
	check(shop.slot_hover[0] == 0.0 and not shop.backpack_open, "restart resets shop visual state")
	for id in ["heavy","overdrive","broker"]:
		var desc: String = {"heavy":"进化","overdrive":"代价","broker":"任务"}[id]
		check(not game.SaloonCards.category({"id":id,"desc":desc}).is_empty(), "card category has readable label")
	game.free()
	await process_frame
	if not failed:
		print("ALL ", checks, " SALOON UI CHECKS PASSED")
	quit(1 if failed else 0)
