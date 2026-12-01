## 独立渲染硬币纹理验证：金/银各存一张
## 用法: godot --path . --script tests/shot_coin3d.gd
extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name().contains("headless"):
		push_error("需要窗口渲染")
		quit(1)
		return
	var Coin3DScript := load("res://scripts/coin3d.gd")
	var root := get_root()
	for variant in ["gold", "silver"]:
		var vp: SubViewport = Coin3DScript.new()
		vp.variant = variant
		root.add_child(vp)
		for i in range(8):
			await root.get_tree().process_frame
		var img: Image = vp.get_texture().get_image()
		img.save_png("res://tmp_coin_%s.png" % variant)
		print("SAVED tmp_coin_%s.png" % variant)
		vp.queue_free()
	quit(0)
