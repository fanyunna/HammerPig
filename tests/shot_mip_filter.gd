## 排查：mipmap 贴图在默认 filter 下是否还能画出来
## 用法: godot --path . --script tests/shot_mip_filter.gd
extends SceneTree

const SRC := "res://assets/art/coin_frames_hi/coin_gold_05.png"
const D := 25.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name().contains("headless"):
		quit(1)
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(300, 120)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var bg := ColorRect.new()
	bg.color = Color("#26402f")
	bg.size = Vector2(300, 120)
	vp.add_child(bg)

	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC))
	var plain := ImageTexture.create_from_image(img)
	var mipped := img.duplicate() as Image
	mipped.generate_mipmaps()
	var tex_mip := ImageTexture.create_from_image(mipped)

	var a := Node2D.new()
	a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	a.draw.connect(func() -> void:
		a.draw_texture_rect(plain, Rect2(30, 48, D, D), false)
		a.draw_texture_rect(tex_mip, Rect2(100, 48, D, D), false)
	)
	vp.add_child(a)

	var b := Node2D.new()
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.draw.connect(func() -> void:
		b.draw_texture_rect(tex_mip, Rect2(170, 48, D, D), false)
		b.draw_texture_rect(tex_mip, Rect2(240, 30, D * 2, D * 2), false)
	)
	vp.add_child(b)

	for i in range(8):
		await get_root().get_tree().process_frame
	var shot: Image = vp.get_texture().get_image()
	shot.save_png("res://tmp_mip_filter.png")
	print("SAVED tmp_mip_filter.png")
	quit(0)
