extends SceneTree

## 硬币接入验证：直接注入确定性的飞币（金）与爆币（银），冻结时间截图

var game


func _initialize() -> void:
	run.call_deferred()


func snap(file: String) -> void:
	for i in range(4):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://" + file)
	print("SAVED ", file)


func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.intro_open = false
	game.story_page = 99
	game.story_t = 999.0
	game.phase = "playing"
	# 注入 3 枚金币的三种相位：弹出中 / 已落在桌上 / 正飞向钱堆
	Engine.time_scale = 0.01
	var duration := 0.66
	var phases := [0.20, 0.38, 0.85]
	for i in range(3):
		game.coin_flights.append({
			"from": Vector2(420 + i * 40, 480 + i * 20),
			"table_spot": Vector2(460 + i * 70, 560 + i * 10),
			"to": game.coin_slot_pos(150 + i),
			"value": 10, "elapsed": duration * phases[i] + i * 0.09,
			"duration": duration, "delay": i * 0.09,
			"arc": 100.0, "spin": float(i) * 2.1,
		})
	# 注入 5 枚爆开的银币（砸猪撒币的粒子）
	for i in range(5):
		game.particles.append({
			"position": Vector2(500 + i * 55, 430 + (i % 2) * 30),
			"velocity": Vector2(120 - i * 40, -160),
			"life": 0.8, "coin": true, "tint": "red",
			"spin": float(i) * 1.3, "spin_speed": 6.0,
		})
	await snap("tmp_play_coins.png")
	Engine.time_scale = 1.0
	print("DONE")
	quit(0)
