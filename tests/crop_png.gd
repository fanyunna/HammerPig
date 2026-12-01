extends SceneTree

## 裁剪截图局部：--script tests/crop_png.gd -- in=x.png out=y.png x=440 y=280 w=340 h=240

func _initialize() -> void:
	run.call_deferred()

func _arg(name: String, def: float) -> float:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] == name:
			return kv[1].to_float()
	return def

func run() -> void:
	var src_path := "res://tmp_play_impact.png"
	var out_path := "res://tmp_crop.png"
	var ox := 0
	var oy := 0
	var w := 300
	var hgt := 300
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() != 2:
			continue
		match kv[0]:
			"in": src_path = kv[1]
			"out": out_path = kv[1]
			"x": ox = int(kv[1].to_float())
			"y": oy = int(kv[1].to_float())
			"w": w = int(kv[1].to_float())
			"h": hgt = int(kv[1].to_float())
	var img := Image.new()
	img.load(src_path)
	var crop := img.get_region(Rect2i(ox, oy, w, hgt))
	crop.save_png(out_path)
	print("SAVED ", out_path)
	quit()
