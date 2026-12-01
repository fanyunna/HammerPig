extends SceneTree

## 截图工具：直接跳到对局画面，把 3D 锤子画到鼠标位置，用于评估握锤资产在真实场景里的观感。
## 用 Engine.time_scale 冻结时间注入确定性 swing 值，避免帧率波动导致截到不确定的动画相位。

var game


func _initialize() -> void:
	run.call_deferred()


func snap(file: String) -> void:
	for i in range(4):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://" + file)
	print("SAVED ", file)


## 注入确定的 swing 值并冻结时间流逝（delta≈0，punch 不衰减），截完恢复
func snap_swing(file: String, swing_val: float) -> void:
	Engine.time_scale = 0.01
	game.swing = swing_val
	await snap(file)
	Engine.time_scale = 1.0
	game.swing = 0.0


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
	await snap("tmp_play_standby.png")
	# swing 计时器 0.30s 总长：progress = 1 - swing/0.30
	# 下砸段 progress<0.32，贴桌段 0.32~0.40，回弹段 >0.40
	await snap_swing("tmp_play_down.png", 0.26)   # progress 0.133：下砸中段
	await snap_swing("tmp_play_impact.png", 0.20) # progress 0.333：贴桌接触帧
	await snap_swing("tmp_play_rebound.png", 0.10) # progress 0.667：回弹中段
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
