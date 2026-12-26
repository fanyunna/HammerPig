extends SceneTree

## 实机封面截图：真实窗口渲染开场封面 1280x800，输出 PNG 供排版核对。
## 运行：godot --path . --script res://tests/shot_cover.gd （不要加 --headless）

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in range(8):
		await process_frame
	Input.warp_mouse(Vector2(1180, 730))
	for i in range(4):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("E:/game/tmp_workspace/cover_ingame.png")
	print("SAVED cover_ingame.png intro_open=", game.intro_open)
	quit(0)
