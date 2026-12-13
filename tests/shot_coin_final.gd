## 最终对比：旧 256 帧 vs 新 512 帧，均带 mipmap，在 66/38/22px 下绘制
## 用法: godot --path . --script tests/shot_coin_final.gd
extends SceneTree

const SIZES := [66, 38, 22]
const W := 360
const H := 110

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name().contains("headless"):
		push_error("需要窗口渲染")
		quit(1)
		return
	await _shot("old", "res://assets/art/coin_frames/coin_gold_05.png")
	await _shot("new", "res://assets/art/coin_frames_hi/coin_gold_05.png")
	quit(0)

func _shot(tag: String, src: String) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(src))
	if img == null or img.is_empty():
		push_error("读不到 " + src)
		return
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)

	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var bg := ColorRect.new()
	bg.color = Color("#26402f")
	bg.size = Vector2(W, H)
	vp.add_child(bg)

	var node := Node2D.new()
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.draw.connect(func() -> void:
		var x := 70.0
		for s in SIZES:
			var d := float(s)
			node.draw_texture_rect(tex, Rect2(x - d * 0.5, H * 0.5 - d * 0.5, d, d), false)
			x += 110.0
	)
	vp.add_child(node)

	for i in range(10):
		await get_root().get_tree().process_frame
	var shot: Image = vp.get_texture().get_image()
	shot.save_png("res://tmp_final_%s.png" % tag)
	print("SAVED tmp_final_%s.png" % tag)
	vp.queue_free()
