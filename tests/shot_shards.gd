extends SceneTree

## 三种猪碎片对比：粉猪粉色瓷片 / 木纹猪细长木屑 / 波点猪奶白波点瓷片
## 冻结在爆开后 0.18 秒，一组截图直接看出差异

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
	game.particles.clear()
	game.settings["burst_coin_base"] = 0 # 不要金币挡住碎片
	var groups := [
		{"kind": "piggy", "label": "粉猪 · 陶瓷片", "x": 250.0},
		{"kind": "wood", "label": "木纹猪 · 木屑", "x": 640.0},
		{"kind": "dots", "label": "波点猪 · 波点瓷片", "x": 1030.0},
	]
	for g in groups:
		var center := Vector2(float(g["x"]), 430.0)
		var start: int = game.particles.size()
		game.spawn_particles(center, String(g["kind"]), 5)
		for p in game.particles.slice(start, game.particles.size()):
			# 手动推进 0.18 秒（Engine.time_scale 冻结后不会自己走）
			p.life -= 0.18
			p.position += p.velocity * 0.18
			p.velocity.y += 480.0 * 0.18
			p.spin += float(p.get("spin_speed", 0.0)) * 0.18
		game.popups.append({"position": Vector2(float(g["x"]) - 100.0, 300.0),
			"life": 3.0, "text": String(g["label"]), "size": 22, "color": Color("#fff2e2")})
	Engine.time_scale = 0.01
	await snap("tmp_shard_types.png")
	Engine.time_scale = 1.0
	print("DONE particles=", game.particles.size())
	quit(0)
