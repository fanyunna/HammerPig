extends SceneTree

## 渲染 3D 雕塑粉猪的高清透明底封面图（替换标题画面的旧 AI 素材封面）
## 用法：--path . --script tests/shot_pig_cover.gd

func _initialize() -> void:
	_run()

func _run() -> void:
	var raw := FileAccess.get_file_as_string("res://data/balance.json")
	var data: Dictionary = JSON.parse_string(raw) if raw != "" else {}
	var types: Array = data.get("pig_types", [])
	var piggy: Dictionary = {}
	for t in types:
		if String(t.get("id", "")) == "piggy":
			piggy = t
			break
	var vp: SubViewport = load("res://scripts/pig3d.gd").new()
	vp.size = Vector2i(640, 640)
	root.add_child(vp)
	await process_frame
	vp.apply_type(piggy)
	await process_frame
	await process_frame
	await process_frame
	var img: Image = vp.get_texture().get_image()
	img.save_png("res://assets/art/piggy_3d_cover.png")
	print("SAVED assets/art/piggy_3d_cover.png ", img.get_width(), "x", img.get_height())
	vp.free()
	quit(0)
