extends SceneTree

## UV 探针：渲染 Hammer3D 视口并输出拳头（肤色）质心的 UV，
## 可在画面上叠加十字标记（uv坐标）用于实测打击面中心。
## 用法：--script tests/uv_probe.gd -- pitch=-55 yaw=-25 scale=0.72 out=probe.png m1x=0.45 m1y=0.32 m2x=0.43 m2y=0.6

func _initialize() -> void:
	run.call_deferred()

func _arg(name: String, def: float) -> float:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] == name:
			return kv[1].to_float()
	return def

func _has(name: String) -> bool:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] == name:
			return true
	return false

func _cross(img: Image, uv: Vector2, col: Color) -> void:
	var s := 512
	var c := Vector2i(int(uv.x * s), int(uv.y * s))
	for d in range(-9, 10):
		var px := c + Vector2i(d, 0)
		var py := c + Vector2i(0, d)
		if px.x >= 0 and px.x < s:
			img.set_pixel(px.x, c.y, col)
		if py.y >= 0 and py.y < s:
			img.set_pixel(c.x, py.y, col)

func run() -> void:
	Hammer3D.grip_pitch_deg = _arg("pitch", 0.0)
	Hammer3D.grip_yaw_deg = _arg("yaw", -25.0)
	Hammer3D.grip_roll_deg = _arg("roll", 0.0)
	Hammer3D.grip_scale = _arg("scale", 0.72)
	var h := Hammer3D.new()
	h.size = Vector2i(512, 512)
	root.add_child(h)
	for i in range(6):
		await process_frame
	var img: Image = h.get_texture().get_image()
	# 拳头质心：肤色像素（亮暖色，排除红柄：红柄 g/b 更低更饱和）
	var sum := Vector2.ZERO
	var n := 0
	for y in range(512):
		for x in range(512):
			var c := img.get_pixel(x, y)
			if c.a > 0.85 and c.r > 0.72 and c.g > 0.48 and c.b > 0.35 and c.r > c.b + 0.12:
				sum += Vector2(x, y)
				n += 1
	if n > 0:
		var fist := sum / float(n) / 512.0
		print("FIST_UV %.4f %.4f  (n=%d)" % [fist.x, fist.y, n])
	else:
		print("FIST_UV none")
	if _has("m1x"):
		_cross(img, Vector2(_arg("m1x", 0), _arg("m1y", 0)), Color(0, 1, 0, 1))
	if _has("m2x"):
		_cross(img, Vector2(_arg("m2x", 0), _arg("m2y", 0)), Color(1, 0.3, 1, 1))
	var out := "tmp_uv_probe.png"
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] == "out":
			out = kv[1]
	img.save_png("res://" + out)
	print("SAVED ", out)
	quit()
