extends SceneTree

## 渲染 Hammer3D 视口（锤子+GLB 手，与游戏内完全同构），用于迭代手部挂载变换。
## 用法：--script tests/shot_grip3d.gd -- roll=3.14159 y=0.22 scale=5.0
func _initialize() -> void:
	run.call_deferred()

func _arg(name: String, def: float) -> float:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] == name:
			return kv[1].to_float()
	return def

func run() -> void:
	Hammer3D.glb_hand_roll = _arg("roll", PI)
	Hammer3D.use_glb_hand = _arg("glb", 1.0) > 0.5 # glb=0 渲染原版程序化拳头
	Hammer3D.grip_pitch_deg = _arg("pitch", 0.0)
	Hammer3D.grip_yaw_deg = _arg("yaw", 0.0)
	Hammer3D.grip_scale = _arg("scale", 1.15)
	var h := Hammer3D.new()
	h.size = Vector2i(512, 512)
	root.add_child(h)
	for i in range(6):
		await process_frame
	var img: Image = h.get_texture().get_image()
	var file := "tmp_shot_hammer3d.png"
	img.save_png("res://" + file)
	print("SAVED ", file, " roll=", Hammer3D.glb_hand_roll)
	quit()
