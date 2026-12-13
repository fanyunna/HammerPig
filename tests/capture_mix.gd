extends SceneTree

## 实录：把游戏真实运行时 Master 总线的输出抓成 wav（含 BGM + 音效 + 底噪）。
## 必须非 headless 跑（headless 的 Dummy 音频驱动不出声，抓不到东西）：
##   godot --path . --script res://tests/capture_mix.gd

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.intro_open = false
	game.story_page = 99
	game.story_t = 999.0
	game.phase = "playing"
	await process_frame
	var cap = load("res://tests/cap_node.gd").new()
	root.add_child(cap)
