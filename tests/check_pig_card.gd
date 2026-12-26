extends SceneTree

var failures := 0
var checks := 0
var game
var shop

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
	game.story_page = 99
	game.story_t = 999.0
	game.reset_game()
	game.intro_open = false
	shop = game.get_node("ShopLayer")
	shop.call("open_panel")
	shop.call("_select_tab", 0)
	game.score = 800

	# 点货架上的黑金猪 → 先弹介绍卡，不直接扣钱
	shop.call("_open_pig_card", "blackgold")
	var layer: Control = shop.get("_card_layer")
	check(layer.visible, "pig card opens on click")
	check(shop.get("_card_title").text == "黑金猪", "title shows pig name")
	check(shop.get("_card_price").text == "¥300", "price shown")
	check(String(shop.get("_card_skill").text) == "特性：45 血 · 硬 · 中速", "feature line has no hardcoded coin value")
	check("金币掉落：基准 ¥30" in String(shop.get("_card_desc").text), "unconfigured pig shows base value from config")

	# 木纹猪配了概率档位：介绍卡逐档读取，不写死金额
	shop.call("_open_pig_card", "wood")
	check("金币掉落（按概率）" in String(shop.get("_card_desc").text), "drop table read from pig_coin_drops")
	check("58%" in String(shop.get("_card_desc").text) and "8%" in String(shop.get("_card_desc").text),
		"drop chances shown per tier")
	shop.call("_open_pig_card", "blackgold")
	check(game.score == 800 and not game.unlocked_pig_ids.has("blackgold"), "no charge before confirming purchase")
	check(not shop.get("_card_buy").disabled, "buy button enabled when affordable")

	# 余额不足时按钮置灰并提示差额
	game.score = 100
	shop.call("_open_pig_card", "blackgold")
	check(shop.get("_card_buy").disabled, "buy button disabled when short on cash")
	check("还差 ¥200" in String(shop.get("_card_notice").text), "notice shows shortfall")

	# 钱够 → 点购买 → 扣钱解锁、关介绍卡、弹庆祝画面
	game.score = 800
	shop.call("_open_pig_card", "blackgold")
	shop.call("_on_card_buy_pressed")
	check(game.score == 500, "purchase deducts 300")
	check(game.unlocked_pig_ids.has("blackgold"), "purchase unlocks pig")
	check(not layer.visible, "intro card closes on purchase")
	var unlock: Node = game.get_node_or_null("PigUnlockLayer")
	check(unlock != null and unlock.call("is_panel_open"), "unlock celebration opens")
	unlock.call("close_panel")

	# 已解锁的猪再点 → 介绍卡按钮显示「已解锁」且禁用
	shop.call("_open_pig_card", "blackgold")
	check(shop.get("_card_buy").text == "已解锁" and shop.get("_card_buy").disabled,
		"already unlocked pig shows disabled button")
	shop.call("_close_item_card")
	check(not layer.visible, "Esc / mask closes pig card")

	print("CHECKS ", checks, " FAILURES ", failures)
	quit(failures)
