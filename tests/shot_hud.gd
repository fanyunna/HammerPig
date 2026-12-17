extends SceneTree

## 截一张对局 HUD，确认右上角"♪ 房间音乐 · B 关"这行有没有压到别的东西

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
	Input.warp_mouse(Vector2(900, 520))
	for i in range(6):
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://tmp_hud_music.png")
	print("SAVED tmp_hud_music.png")
	quit(0)
