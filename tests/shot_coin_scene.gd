## 对局截图：撒币的落桌 + 金币与锤子的前后关系
## 用法: godot --path . --script tests/shot_coin_scene.gd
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
	game.phase = "playing"
	# 锤子先挪开，单独看撒币
	Input.warp_mouse(Vector2(1000, 620))
	for i in range(6):
		await process_frame

	# 1) 空中：撒币刚炸开，看影子有没有把币"压"在桌上
	game.spawn_particles(Vector2(560, 400), "piggy", 14)
	for i in range(16):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://tmp_scene_coins_air.png")
	print("SAVED tmp_scene_coins_air.png")

	# 2) 落定：再等 0.9 秒，币应该躺在桌面、影子收紧
	for i in range(54):
		await process_frame
	img = root.get_texture().get_image()
	img.save_png("res://tmp_scene_coins_land.png")
	print("SAVED tmp_scene_coins_land.png")

	# 3) 赌局 ready：金币躺在桌上，锤子悬在它上方，锤头必须压在币上
	game.gamble_state = "ready"
	game.gamble_used = false
	game.gamble_t = 99.0
	game.gamble_bet = 10
	var slot: Rect2 = game.COIN_SLOT
	Input.warp_mouse(slot.get_center() + Vector2(0, 4))
	for i in range(8):
		await process_frame
	img = root.get_texture().get_image()
	img.save_png("res://tmp_scene_gamble_ready.png")
	print("SAVED tmp_scene_gamble_ready.png")

	# 4) 赌局 flip：翻转中途截一帧，正反面应该真的不同
	game.gamble_heads = false
	game.gamble_state = "flip"
	game.gamble_t = game.GAMBLE_FLIP_TIME * 0.30
	for i in range(3):
		await process_frame
	img = root.get_texture().get_image()
	img.crop(1280, 800)
	img.save_png("res://tmp_scene_gamble_flip_a.png")
	game.gamble_t = game.GAMBLE_FLIP_TIME * 0.62
	for i in range(3):
		await process_frame
	img = root.get_texture().get_image()
	img.save_png("res://tmp_scene_gamble_flip_b.png")
	print("SAVED flip frames")

	# 5) 落定：反面朝上，币应该躺平、人像和「1912」正着读
	game.gamble_heads = false
	game.gamble_state = "flip"
	game.gamble_t = game.GAMBLE_FLIP_TIME * 0.995
	for i in range(6):
		await process_frame
	img = root.get_texture().get_image()
	img.save_png("res://tmp_scene_gamble_result.png")
	print("SAVED tmp_scene_gamble_result.png")
	quit(0)
