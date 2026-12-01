extends SceneTree

## 逐个渲染 7 个猪种的 3D 视口截图，验证雕塑模型换色/配件/透明都正常。
## 用法：--path . --script tests/shot_pig_types.gd

func _initialize() -> void:
	_run()

func _run() -> void:
	var raw := FileAccess.get_file_as_string("res://data/balance.json")
	var data: Dictionary = JSON.parse_string(raw) if raw != "" else {}
	var types: Array = data.get("pig_types", [])
	if types.is_empty():
		push_error("balance.json 没有 pig_types")
		quit(1)
		return
	var size := 192
	for i in range(types.size()):
		var t: Dictionary = types[i]
		var id := String(t.get("id", "piggy"))
		var vp: SubViewport = load("res://scripts/pig3d.gd").new()
		vp.size = Vector2i(size, size)
		root.add_child(vp)
		await process_frame
		vp.apply_type(t)
		# 摆个朝向：轻微侧转能看到立体感
		await process_frame
		await process_frame
		var img: Image = vp.get_texture().get_image()
		img.save_png("res://pig_%s.png" % id)
		print("SAVED pig_%s.png" % id)
		vp.free()
	quit(0)
