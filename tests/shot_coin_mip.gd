## 对比：同一张金币帧，无 mipmap vs 有 mipmap，缩小到 66/38/22px 的画面
## 用法: godot --path . --script tests/shot_coin_mip.gd
extends SceneTree

const SRC := "res://assets/art/coin_frames/coin_gold_05.png"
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
	for use_mip in [false, true]:
		await _shot(use_mip)
	quit(0)

func _shot(use_mip: bool) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC))
	if img == null or img.is_empty():
		push_error("读不到 " + SRC)
		return
	if use_mip:
		img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)

	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var bg := ColorRect.new()
	bg.color = Color("#26402f")
	bg.size = Vector2(W, H)
	vp.add_child(bg)

	var node := Node2D.new()
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if use_mip else CanvasItem.TEXTURE_FILTER_LINEAR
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
	shot.save_png("res://tmp_mip_%s.png" % ("on" if use_mip else "off"))
	print("SAVED tmp_mip_%s.png" % ("on" if use_mip else "off"))
	vp.queue_free()
