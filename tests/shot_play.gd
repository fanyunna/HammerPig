extends SceneTree

## 截图工具：直接跳到对局画面，把 3D 锤子画到鼠标位置，用于评估握锤资产在真实场景里的观感。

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
	Input.warp_mouse(Vector2(880, 560))
	await snap("tmp_play_hammer.png")
	Input.warp_mouse(Vector2(620, 420))
	await snap("tmp_play_hammer2.png")
	# 挥锤瞬间（swing 计时器走一半，看旋转/缩放是否自然）
	game.swing = 0.08
	game.impact_timer = 0.09
	game.impact_broken = false
	game.impact_position = Vector2(620, 420)
	await snap("tmp_play_swing.png")
	game.swing = 0.30 # 砸击瞬间：snap 等4帧后 swing≈0.23，仍在贴桌阶段（progress<0.4，pitch=-90）
	await snap("tmp_play_impact.png")
	game.swing = 0.16 # 回弹阶段：snap 时 swing≈0.09，progress≈0.7，punch≈0.6
	await snap("tmp_play_swing.png")
	game.swing = 0.0
	# 移动倾斜：连续 warp 模拟真实拖动，让 update_hammer_lean 自己算出倾角
	for i in range(10):
		Input.warp_mouse(Vector2(830 + i * 12, 560))
		await process_frame
	await snap("tmp_play_lean_r.png")
	for i in range(10):
		Input.warp_mouse(Vector2(950 - i * 14, 540))
		await process_frame
	await snap("tmp_play_lean_l.png")
	print("DONE")
	quit(0)
