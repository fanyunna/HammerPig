## 生成自定义鼠标光标：锤子造型（常态银锤 / 悬停金色高亮锤）
## 用法: godot --path . --script tools/gen_cursor.gd
## 用 SVG 矢量绘制，再用 Image.load_svg_from_buffer 光栅化并降采样成 48x48 PNG。
extends SceneTree

const OUT := "res://assets/art/"
const SIZE := 48
# 锤子在局部坐标里的布局：原点 = 敲击面中心（也就是热点），锤头 x 0..23、y -6.5..6.5；
# 手柄从锤头中部（x≈8.5..14.5）向下伸。外层 transform 把它摆到画布左上并把热点放到 (HOT_X, HOT_Y)。
const TX := 5.5
const TY := 16.0
const ANGLE := -24.0
const HOT := Vector2(5.5, 16.0)


func _initialize() -> void:
	var svgs := {
		"cursor_hammer": _svg(false),
		"cursor_hammer_hover": _svg(true),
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
	var head_fill := "url(#gold)" if hover else "url(#steel)"
	var head_hi := "#fff7c2" if hover else "#ffffff"
	var sparkle := ""
	var glow := ""
	if hover:
		glow = '<circle cx="13.5" cy="12.5" r="14" fill="url(#halo)"/>'
		sparkle = '<g fill="#fff6c8"><path d="M35 3.5 l1.3 3.1 3.1 1.3 -3.1 1.3 -1.3 3.1 -1.3 -3.1 -3.1 -1.3 3.1 -1.3z"/>' \
			+ '<path d="M6 3 l0.9 2.1 2.1 0.9 -2.1 0.9 -0.9 2.1 -0.9 -2.1 -2.1 -0.9 2.1 -0.9z" opacity="0.85"/></g>'
	return ("""<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
<defs>
<linearGradient id="steel" x1="0" y1="0" x2="0" y2="1">
	<stop offset="0" stop-color="#ffffff"/>
	<stop offset="0.34" stop-color="#dfe5ee"/>
	<stop offset="0.68" stop-color="#a9b4c4"/>
	<stop offset="1" stop-color="#6c7a8f"/>
</linearGradient>
<linearGradient id="gold" x1="0" y1="0" x2="0" y2="1">
	<stop offset="0" stop-color="#fff6c0"/>
	<stop offset="0.34" stop-color="#ffd964"/>
	<stop offset="0.7" stop-color="#f0ab2a"/>
	<stop offset="1" stop-color="#b97312"/>
</linearGradient>
<radialGradient id="halo" cx="0.5" cy="0.5" r="0.5">
	<stop offset="0" stop-color="#ffe27a" stop-opacity="0.55"/>
	<stop offset="0.55" stop-color="#ffcc4d" stop-opacity="0.2"/>
	<stop offset="1" stop-color="#ffcc4d" stop-opacity="0"/>
</radialGradient>
<linearGradient id="wood" x1="0" y1="0" x2="1" y2="0">
	<stop offset="0" stop-color="#f4bd74"/>
	<stop offset="0.45" stop-color="#df9a4c"/>
	<stop offset="1" stop-color="#b06c2e"/>
</linearGradient>
<linearGradient id="grip" x1="0" y1="0" x2="1" y2="0">
	<stop offset="0" stop-color="#a05f2c"/>
	<stop offset="0.5" stop-color="#7c431d"/>
	<stop offset="1" stop-color="#592d12"/>
</linearGradient>
</defs>
%(glow)s
<g transform="translate(%(tx)s %(ty)s) rotate(%(ang)s)">
	<!-- 木柄：圆角 + 深棕描边 + 握把缠带 -->
	<rect x="8.5" y="4.5" width="6" height="30.5" rx="3" fill="url(#wood)" stroke="#2b2118" stroke-width="2.6"/>
	<path d="M9.6 8.5 V 27.5" stroke="#ffe0a8" stroke-width="1.25" stroke-linecap="round" opacity="0.8"/>
	<rect x="8.3" y="23" width="6.4" height="9.5" rx="2.6" fill="url(#grip)" stroke="#2b2118" stroke-width="2.1"/>
	<path d="M9.8 26.2 H 13.2 M9.8 29.2 H 13.2" stroke="#e8b478" stroke-width="0.9" opacity="0.55"/>
	<!-- 锤头：圆角钢块 + 两端箍线 + 顶部高光 + 敲击面 -->
	<rect x="0" y="-6.5" width="23" height="13" rx="4.4" fill="%(head)s" stroke="#2b2118" stroke-width="2.7"/>
	<path d="M3.4 -5.4 V 5.4 M19.4 -5.4 V 5.4" stroke="#4f3a24" stroke-width="1.15" opacity="0.45"/>
	<rect x="3.2" y="-4.9" width="14.2" height="3.1" rx="1.55" fill="%(hi)s" opacity="0.66"/>
	<ellipse cx="2.2" cy="0" rx="1.5" ry="4.6" fill="%(hi)s" opacity="0.72"/>
	<path d="M1.6 4.9 Q 11.5 7.4 21.2 4.6" stroke="#4f3a24" stroke-width="0.9" fill="none" opacity="0.35"/>
</g>
%(sparkle)s
</svg>""").replace("%(glow)s", glow).replace("%(sparkle)s", sparkle) \
		.replace("%(tx)s", str(TX)).replace("%(ty)s", str(TY)).replace("%(ang)s", str(ANGLE)) \
		.replace("%(head)s", head_fill).replace("%(hi)s", head_hi)
