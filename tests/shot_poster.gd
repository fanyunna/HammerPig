extends SceneTree

## 海报素材截图：真实窗口渲染，输出 1280x800 PNG 到 poster_shots/。
## 运行：godot --path . --script res://tests/shot_poster.gd （不要加 --headless）

const OUT_DIR := "res://poster_shots/"

var game
var orig_income := 135


func _initialize() -> void:
	run.call_deferred()


func clear_notices() -> void:
	game.bill_notice_open = false
	game.bill_notice_tag = ""
	game.bill_review_active = false
	game.collection_flash = 0.0
	game.pending_challenge.clear()
	game.popups.clear()
	game.day_events.warn_id = ""
	game.day_events.warn_t = 0.0


func snap(name: String, frames := 6) -> void:
	for i in range(frames):
		if game != null:
			clear_notices()
		await process_frame
	var img: Image = root.get_texture().get_image()
	var path := OUT_DIR + name + ".png"
	img.save_png(path)
	print("SAVED ", path)


func setup_play() -> void:
	game.intro_open = false
	game.story_page = 99
	game.story_t = 999.0
	game.phase = "playing"
	game.day_events._close()
	game.shop.close_all()
	game.bill_open = false
	game.bill_detail = -1
	clear_notices()
	orig_income = int(game.bill_data.get("income_per_game_day", 135))
	game.bill_data["income_per_game_day"] = 999999 # 冻结日历推进，免得截图途中弹出账单通知
	game.bills.clear()
	var sample_bill: Dictionary = game.make_bill_for_day(1)
	if not sample_bill.is_empty():
		sample_bill["due_day"] = 30
		sample_bill["overdue"] = false
		game.bills.append(sample_bill)
	game.sort_bills()
	game.bills_fx.sync(game.bills)
	game.score = 1800
	game.broken = 24
	game.game_day = 1
	game.earned_total = 0.0
	game.stamina = 168.0
	game.combo_count = 0
	game.combo_timer = 0.0
	game.pile_coins_shown = float(game.balance_coin_total(float(game.score)))
	game.swing = 0.0
	game.charging = false
	game.charge_t = 0.0
	game.particles.clear()
	game.popups.clear()
	game.impact_timer = 0.0


func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame

	# 1. 封面主视觉
	Input.warp_mouse(Vector2(1220, 770))
	await snap("01_cover", 6)

	setup_play()
	await process_frame

	# 2. 主玩法：举锤瞬间（桌面中央空位，锤子扬起，钱堆饱满、猪与货架齐全）
	Input.warp_mouse(Vector2(600, 460))
	Engine.time_scale = 0.001
	game.swing = game.swing_duration * (1.0 - game.SWING_RAISE / game.SWING_TIME)
	await snap("02_gameplay_raise", 6)

	# 3. 砸碎瞬间：金币飞溅 + 陶片 + 冲击波（先跑一小段真实粒子动画再冻结）
	Engine.time_scale = 1.0
	game.swing = 0.0
	var aim := Vector2(400, 420)
	if game.pigs.size() > 0:
		aim = game.pigs[0].position + Vector2(10, -6)
	Input.warp_mouse(aim)
	game.spawn_particles(aim, "", 40)
	game.spawn_hit_shards(aim, "piggy")
	for i in range(10):
		clear_notices()
		await process_frame
	Engine.time_scale = 0.001
	game.swing = game.swing_duration * (1.0 - (game.SWING_CONTACT + 0.015) / game.SWING_TIME)
	game.impact_timer = 0.05
	game.impact_position = aim
	game.impact_broken = true
	await snap("03_gameplay_impact", 6)
	game.impact_timer = 0.0
	game.swing = 0.0
	Engine.time_scale = 1.0

	# 4. 三选一强化卡（翻到正面，卡面文字完整）
	Input.warp_mouse(Vector2(1220, 770))
	game.open_card()
	game.card_pop = 2.0
	await snap("04_cards", 6)
	game.phase = "playing"
	game.card_pop = 0.0
	await process_frame

	# 5. 摊开的账单（按真实规则生成多张，账本更饱满）
	for d in range(8):
		var b: Dictionary = game.make_bill_for_day(d + 2)
		if not b.is_empty():
			b["due_day"] = 10 + d * 2
			b["overdue"] = false
			game.bills.append(b)
	game.sort_bills()
	game.bills_fx.sync(game.bills)
	game.bill_data["income_per_game_day"] = orig_income # 恢复显示，账本底栏才是真实数值
	game.bill_open = true
	await snap("05_bills", 6)
	game.bill_open = false
	await process_frame

	# 6. 命运金币下注
	game.open_gamble_bet()
	await snap("06_fate_coin", 6)
	game._cancel_gamble_bet()
	await process_frame

	print("ALL POSTER SHOTS DONE")
	quit(0)
