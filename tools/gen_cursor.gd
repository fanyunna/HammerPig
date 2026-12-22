## 生成自定义鼠标光标：金色立体箭头（常态 / 悬停更亮）
## 用法: godot --path . --script tools/gen_cursor.gd
## 用 SVG 矢量绘制，再用 Image.load_svg_from_buffer 光栅化并降采样成 48x48 PNG。
## 热点在箭尖 (HOT)，点击时刚好用箭尖点在目标上。
extends SceneTree

const OUT := "res://assets/art/"
const SIZE := 48
const HOT := Vector2(3.0, 2.0) # 与 scripts/main.gd 的 CURSOR_HOTSPOT 保持一致


func _initialize() -> void:
	var svgs := {
		"cursor_gold": _svg(false),
		"cursor_gold_hover": _svg(true),
	}
	for name in svgs.keys():
		var img := Image.new()
		var err := img.load_svg_from_buffer(String(svgs[name]).to_utf8_buffer(), 4.0)
		if err != OK:
			push_error("SVG raster failed: %s (%s)" % [name, err])
			quit(1)
			return
		img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		img.save_png(ProjectSettings.globalize_path(OUT + String(name) + ".png"))
		print("SAVED ", OUT, name, ".png ", img.get_size())
		if OS.has_environment("CURSOR_PREVIEW"):
			_make_preview(String(svgs[name]), name)
	print("DONE")
	quit(0)


func _make_preview(svg: String, name: String) -> void:
	# 放大 4 倍预览 + 标出热点（品红十字），只用于本地检查后删除
	var big := Image.new()
	big.load_svg_from_buffer(svg.to_utf8_buffer(), 4.0)
	var hx := int(HOT.x * 4)
	var hy := int(HOT.y * 4)
	for t in range(-16, 17):
		_put(big, Vector2i(hx + t, hy), Color(1, 0, 1))
		_put(big, Vector2i(hx, hy + t), Color(1, 0, 1))
	big.save_png(ProjectSettings.globalize_path("res://tmp_cursor_preview_" + name + ".png"))


func _put(img: Image, p: Vector2i, c: Color) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
		img.set_pixel(p.x, p.y, c)


func _svg(hover: bool) -> String:
	# 参考原版指针：金铜双面立体箭头（左侧亮面、右侧暗面、尾部中间调），深棕描边
	var fill_light := "url(#lightHover)" if hover else "url(#light)"
	var fill_dark := "url(#darkHover)" if hover else "url(#dark)"
	var fill_tail := "url(#tailHover)" if hover else "url(#tail)"
	var glow := ""
	if hover:
		glow = '<circle cx="15" cy="20" r="24" fill="url(#halo)"/>'
	return ("""<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
<defs>
<linearGradient id="light" x1="0" y1="0" x2="1" y2="1">
	<stop offset="0" stop-color="#f4d6a0"/>
	<stop offset="0.52" stop-color="#d2a367"/>
	<stop offset="1" stop-color="#b28149"/>
</linearGradient>
<linearGradient id="lightHover" x1="0" y1="0" x2="1" y2="1">
	<stop offset="0" stop-color="#fff0c8"/>
	<stop offset="0.5" stop-color="#f3c47d"/>
	<stop offset="1" stop-color="#d8a25a"/>
</linearGradient>
<linearGradient id="dark" x1="0" y1="0" x2="1" y2="1">
	<stop offset="0" stop-color="#c09055"/>
	<stop offset="1" stop-color="#8a5f33"/>
</linearGradient>
<linearGradient id="darkHover" x1="0" y1="0" x2="1" y2="1">
	<stop offset="0" stop-color="#e7b673"/>
	<stop offset="1" stop-color="#b07b43"/>
</linearGradient>
<linearGradient id="tail" x1="0" y1="0" x2="0" y2="1">
	<stop offset="0" stop-color="#b4844c"/>
	<stop offset="1" stop-color="#7c542b"/>
</linearGradient>
<linearGradient id="tailHover" x1="0" y1="0" x2="0" y2="1">
	<stop offset="0" stop-color="#d3a366"/>
	<stop offset="1" stop-color="#9a6a3a"/>
</linearGradient>
<radialGradient id="halo" cx="0.5" cy="0.5" r="0.5">
	<stop offset="0" stop-color="#ffd98a" stop-opacity="0.42"/>
	<stop offset="0.6" stop-color="#ffc861" stop-opacity="0.14"/>
	<stop offset="1" stop-color="#ffc861" stop-opacity="0"/>
</radialGradient>
</defs>
__GLOW__
<g stroke-linejoin="round">
	<polygon points="3,2 3,37 12.5,28 17,24" fill="__LIGHT__"/>
	<polygon points="3,2 17,24 18.5,25.5 31.5,25.5" fill="__DARK__"/>
	<polygon points="12.5,28 18.5,43 25,40 18.5,25.5 17,24" fill="__TAIL__"/>
	<polyline points="3,2 17,24 18.5,25.5" fill="none" stroke="#ffe8bc" stroke-opacity="0.55" stroke-width="0.9"/>
	<polygon points="3,2 3,37 12.5,28 18.5,43 25,40 18.5,25.5 31.5,25.5"
		fill="none" stroke="#4a2f17" stroke-width="1.3"/>
</g>
</svg>""").replace("__GLOW__", glow).replace("__LIGHT__", fill_light).replace("__DARK__", fill_dark).replace("__TAIL__", fill_tail)
