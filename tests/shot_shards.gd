extends SceneTree

## 陶片可见性验证：注入粉猪砸碎粒子，冻结在爆开后 0.22 秒截图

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
	var center := Vector2(620, 430)
	game.spawn_particles(center, "piggy", 5)
	# 手动推进 0.22 秒（Engine.time_scale 冻结后不会自己走）
	for p in game.particles:
		p.life -= 0.22
		p.position += p.velocity * 0.22
		p.velocity.y += 480.0 * 0.22
		p.spin += float(p.get("spin_speed", 0.0)) * 0.22
	Engine.time_scale = 0.01
	await snap("tmp_shards.png")
	Engine.time_scale = 1.0
	print("DONE particles=", game.particles.size())
	quit(0)
