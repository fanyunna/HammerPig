extends CanvasLayer
## 猪介绍卡 / 解锁庆祝弹窗，对齐原作《Bills Must Be Paid》的「XX 已解锁！」画面。
## 两种进法，共用同一套版式：
##   open_for(id)   —— 商店买下某只猪后的庆祝画面（标题「XX 已解锁！」，按钮「继续」）；
##   open_detail(id) —— 图鉴里点开某只猪的介绍卡（标题「XX Lv.N」，未解锁的是黑影 + ？？？，按钮「关闭」）。
## 布局（1280×800 逻辑分辨率）：
##   顶部金色大标题 → 左侧 3D 猪（缓慢摆动）+ 放射光 → 右侧「HP / 等级 / 金币」卡 + 描述卡 → 底部按钮。
## UI 全部由代码创建，scenes/main.tscn 里只有 CanvasLayer + 一个全屏 Control（UnlockPanel）。
## 关闭：按钮 / Esc / 回车 / 空格。

const Pig3DScript := preload("res://scripts/pig3d.gd")

# ---- 配色：与商店/图鉴面板统一（深棕底 + 金边） ----
const COLOR_TEXT_GOLD := Color(0.96, 0.78, 0.25)
const COLOR_TEXT_LIGHT := Color(0.92, 0.88, 0.82)
const COLOR_TEXT_DIM := Color(0.72, 0.66, 0.58)
const COLOR_TEXT_DARK := Color(0.18, 0.13, 0.07)
const COLOR_CARD_BG := Color(0.10, 0.08, 0.06, 0.96)
const COLOR_CARD_BORDER := Color(0.72, 0.55, 0.12)
const COLOR_BTN_BG := Color(0.16, 0.12, 0.09)
const COLOR_BTN_HOVER := Color(0.26, 0.2, 0.14)
const COLOR_BTN_PRESSED := Color(0.1, 0.08, 0.06)
const COLOR_UI_GOLD := Color("#c79a5e") # 与鼠标光标同色：文字常态金色，悬停/按下变白

# ---- 布局 ----
const PIG_CENTER := Vector2(430.0, 410.0) # 猪 + 放射光的中心（原作里猪在画面中间偏左，右侧放信息卡）
const HOLDER_SIZE := Vector2(640.0, 640.0)
const VIEW_SIZE := Vector2(560.0, 560.0)
const CARD_X := 690.0
const CARD_W := 430.0
const PIG_TARGET_HEIGHT := 0.92 # 模型按包围盒高度归一化后的世界高度

const GLOW_SHADER := """
shader_type canvas_item;
uniform float spin = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.80, 0.40, 1.0);
uniform float rays = 16.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	float a = atan(p.y, p.x) + spin;
	float stripe = smoothstep(0.30, 0.70, abs(sin(a * rays * 0.5)));
	float falloff = pow(clamp(1.0 - r, 0.0, 1.0), 1.5);
	float core = smoothstep(0.62, 0.0, r);
	float alpha = clamp((stripe * 0.40 + core * 0.55) * falloff, 0.0, 1.0);
	COLOR = vec4(tint.rgb, alpha * tint.a);
}
"""

var _main: Node = null
var _font: FontFile = null

var _panel: Control
var _dim: ColorRect
var _holder: Control # 放射光 + 3D 视口，进场时一起缩放淡入
var _glow_mat: ShaderMaterial
var _viewport: SubViewport
var _pivot: Node3D
var _env: Environment
var _key: DirectionalLight3D
var _rim: DirectionalLight3D
var _silhouette_mat: StandardMaterial3D
var _pig: Node3D = null
var _title: Label
var _stat_box: VBoxContainer
var _desc_label: Label
var _stat_card: PanelContainer
var _desc_card: PanelContainer
var _right_col: VBoxContainer
var _continue: Button

var _t := 0.0
var _title_y := 62.0
var _tween: Tween
var _closing := false


func _ready() -> void:
	_main = get_parent() # main.gd 是根节点，动态访问 settings / 等级 API
	if FileAccess.file_exists("res://assets/fonts/SmileySans-Oblique.ttf"):
		_font = FontFile.new()
		if _font.load_dynamic_font("res://assets/fonts/SmileySans-Oblique.ttf") != OK:
			_font = null
	_panel = $UnlockPanel
	_build_ui()


func _build_ui() -> void:
	# 遮罩：压暗后面的商店，鼠标点击被它吞掉（不会点穿到商店里的猪）
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(_on_dim_gui_input)
	_panel.add_child(_dim)

	_holder = Control.new()
	_holder.size = HOLDER_SIZE
	_holder.position = PIG_CENTER - HOLDER_SIZE * 0.5
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.pivot_offset = HOLDER_SIZE * 0.5
	_panel.add_child(_holder)

	var glow := ColorRect.new()
	glow.size = HOLDER_SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = GLOW_SHADER
	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = shader
	glow.material = _glow_mat
	_holder.add_child(glow)

	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.size = VIEW_SIZE
	vpc.position = (HOLDER_SIZE - VIEW_SIZE) * 0.5
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(vpc)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vpc.add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.95, 0.88, 0.80)
	env.ambient_light_energy = 0.80
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
	key.light_energy = 1.30
	key.light_color = Color(1.0, 0.96, 0.90)
	_viewport.add_child(key)
	_key = key
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-8.0, 140.0, 0.0)
	fill.light_energy = 0.50
	_viewport.add_child(fill)
	# 轮廓光：从背后往相机方向打，黑金猪这种深色釉面才看得出外形
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-25.0, 180.0, 0.0)
	rim.light_energy = 1.60
	rim.light_color = Color(1.0, 0.86, 0.60)
	_viewport.add_child(rim)
	_rim = rim

	_pivot = Node3D.new()
	_viewport.add_child(_pivot)

	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0.0, 0.2, 4.1)
	_viewport.add_child(cam)
	cam.look_at(Vector3.ZERO)
	cam.current = true

	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 46)
	_title.add_theme_color_override("font_color", COLOR_TEXT_GOLD)
	_title.add_theme_color_override("font_outline_color", Color(0.10, 0.06, 0.03))
	_title.add_theme_constant_override("outline_size", 8)
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 62.0
	_title.offset_bottom = 132.0
	_font_apply(_title)
	_panel.add_child(_title)

	# 右侧信息列：两张卡放进同一个 VBox，谁长谁短都不会互相压住
	_right_col = VBoxContainer.new()
	_right_col.position = Vector2(CARD_X, 186.0)
	_right_col.add_theme_constant_override("separation", 18)
	_right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_right_col)

	# 上卡：HP / 等级 / 金币掉落三档
	_stat_card = _make_card()
	_stat_box = VBoxContainer.new()
	_stat_box.add_theme_constant_override("separation", 8)
	_stat_card.add_child(_stat_box)
	_right_col.add_child(_stat_card)

	# 下卡：一句话介绍（留两行高度，短的描述也占同样大小，卡片不会忽高忽低）
	_desc_card = _make_card()
	_desc_card.custom_minimum_size = Vector2(CARD_W, 64.0)
	_desc_label = Label.new()
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(CARD_W - 44.0, 0.0)
	_desc_label.add_theme_font_size_override("font_size", 20)
	_desc_label.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
	_font_apply(_desc_label)
	_desc_card.add_child(_desc_label)
	_right_col.add_child(_desc_card)

	_continue = Button.new()
	_continue.text = "继续"
	_continue.size = Vector2(220.0, 58.0)
	_continue.position = Vector2(640.0 - 110.0, 656.0)
	_continue.add_theme_font_size_override("font_size", 24)
	_continue.add_theme_color_override("font_color", COLOR_UI_GOLD)
	_continue.add_theme_color_override("font_hover_color", Color.WHITE)
	_continue.add_theme_color_override("font_pressed_color", Color.WHITE)
	_continue.add_theme_color_override("font_focus_color", COLOR_UI_GOLD)
	_continue.add_theme_stylebox_override("normal", _btn_style(COLOR_BTN_BG))
	_continue.add_theme_stylebox_override("hover", _btn_style(COLOR_BTN_HOVER))
	_continue.add_theme_stylebox_override("pressed", _btn_style(COLOR_BTN_PRESSED))
	_continue.add_theme_stylebox_override("focus", _btn_style(COLOR_BTN_HOVER))
	_font_apply(_continue)
	_continue.pressed.connect(close_panel)
	_panel.add_child(_continue)
	_title_y = _title.position.y


func _make_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(CARD_W, 0.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_CARD_BG
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(2)
	sb.border_color = COLOR_CARD_BORDER
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 16.0
	sb.content_margin_bottom = 16.0
	card.add_theme_stylebox_override("panel", sb)
	return card


func _btn_style(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = COLOR_UI_GOLD
	return sb


func _font_apply(ctrl: Control) -> void:
	if _font != null:
		ctrl.add_theme_font_override("font", _font)


func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_font_apply(label)
	return label


# ---- 数据 ----

func _pig_type(id: String) -> Dictionary:
	var types: Array = []
	if _main != null:
		var from_main: Variant = _main.get("settings")
		if from_main is Dictionary:
			types = (from_main as Dictionary).get("pig_types", [])
	if types.is_empty():
		var file := FileAccess.open("res://data/balance.json", FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if parsed is Dictionary:
				types = (parsed as Dictionary).get("pig_types", [])
	for t: Dictionary in types:
		if String(t.get("id", "")) == id:
			return t
	return {}


func _pig_level(id: String) -> int:
	if _main != null and _main.has_method("pig_level"):
		return int(_main.call("pig_level", id))
	return 1


func _pig_level_mul(id: String) -> float:
	if _main != null and _main.has_method("pig_level_mul"):
		return float(_main.call("pig_level_mul", id))
	return 1.0


func _coin_drops(t: Dictionary) -> Array:
	if _main != null and _main.has_method("pig_coin_drops"):
		return _main.call("pig_coin_drops", t)
	return []


func _is_unlocked(id: String) -> bool:
	if _main == null:
		return true
	var unlocked: Variant = _main.get("unlocked_pig_ids")
	return unlocked is Array and (unlocked as Array).has(id)


# ---- 内容 ----

func _build_pig(t: Dictionary, silhouette := false) -> void:
	if _pig != null and is_instance_valid(_pig):
		_pig.queue_free()
	_pig = Pig3DScript.make_display_model(t)
	_pivot.add_child(_pig)
	# 按可见包围盒归一化到统一高度，并把中心挪到 pivot 原点（相机就盯着原点看）
	var aabb := _visible_aabb(_pig)
	var h: float = aabb.size.y if aabb.size.y > 0.0 else 1.926
	var s: float = PIG_TARGET_HEIGHT / h
	_pig.scale = Vector3.ONE * s
	_pig.position = -(aabb.position + aabb.size * 0.5) * s
	if silhouette:
		# 未解锁的猪压成黑色剪影（与图鉴里一致），细节全靠轮廓光勾出来
		if _silhouette_mat == null:
			_silhouette_mat = StandardMaterial3D.new()
			_silhouette_mat.albedo_color = Color(0.015, 0.012, 0.012)
			_silhouette_mat.roughness = 0.62
			_silhouette_mat.metallic = 0.0
			_silhouette_mat.metallic_specular = 0.25
		for mi in _pig.find_children("*", "MeshInstance3D", true, false):
			var mesh := mi as MeshInstance3D
			if mesh != null:
				mesh.material_override = _silhouette_mat
		_env.ambient_light_energy = 0.80
		_key.light_energy = 1.30
		_rim.light_energy = 2.20
		_t = 0.0
		return
	# 深色釉面（黑金猪）在暗背景上要额外补环境光与轮廓光，否则只剩一团黑
	var dark: bool = Color(String(t.get("color", "#f2999b"))).get_luminance() < 0.12
	_env.ambient_light_energy = 1.30 if dark else 0.80
	_key.light_energy = 2.40 if dark else 1.30
	_rim.light_energy = 3.00 if dark else 1.60
	_t = 0.0


## 合并节点下所有「可见」MeshInstance3D 的包围盒（相对 node 的局部坐标）。
func _visible_aabb(node: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		if mesh == null or not mesh.visible:
			continue
		var visible_in_chain := true
		var cur: Node = mesh.get_parent()
		while cur != null and cur != node:
			if cur is Node3D and not (cur as Node3D).visible:
				visible_in_chain = false
				break
			cur = cur.get_parent()
		if not visible_in_chain:
			continue
		var rel := Transform3D.IDENTITY
		cur = mesh
		while cur != null and cur != node:
			if cur is Node3D:
				rel = (cur as Node3D).transform * rel
			cur = cur.get_parent()
		var b: AABB = rel * mesh.get_aabb()
		result = b if first else result.merge(b)
		first = false
	return result


func _fill_stats(t: Dictionary, id: String, unlocked := true) -> void:
	# 先摘出布局再释放：queue_free 要等帧末才生效，旧行会继续把卡片撑高一截
	for child in _stat_box.get_children():
		_stat_box.remove_child(child)
		child.queue_free()

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 14)
	hp_row.add_child(_make_label("HP", 24, COLOR_TEXT_GOLD))
	hp_row.add_child(_make_label(
		str(int(t.get("hp", 2))) if unlocked else "？", 34, COLOR_TEXT_LIGHT))
	_stat_box.add_child(hp_row)

	var lv_row := HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 14)
	lv_row.add_child(_make_label("等级", 24, COLOR_TEXT_GOLD))
	lv_row.add_child(_make_label(
		("Lv.%d · 掉落 ×%.2f" % [_pig_level(id), _pig_level_mul(id)]) if unlocked else "未解锁",
		22, COLOR_TEXT_LIGHT))
	_stat_box.add_child(lv_row)

	_stat_box.add_child(_make_label("金币", 24, COLOR_TEXT_GOLD))
	if not unlocked:
		_stat_box.add_child(_make_label("？", 22, COLOR_TEXT_LIGHT))
		return
	var drops := _coin_drops(t)
	if drops.is_empty():
		_stat_box.add_child(_make_label("固定 ¥" + str(int(t.get("value", 10))), 22, COLOR_TEXT_LIGHT))
		return
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 6)
	for d: Dictionary in drops:
		var lo := int(d.get("min", 0))
		var hi := int(d.get("max", lo))
		var pct := int(round(float(d.get("chance", 0.0)) * 100.0))
		var coins := int(d.get("coins", 3))
		grid.add_child(_make_label("¥%d~%d" % [lo, hi], 24, COLOR_TEXT_LIGHT))
		grid.add_child(_make_label("%d%%" % pct, 24, COLOR_TEXT_LIGHT))
		grid.add_child(_make_label("%d 枚" % coins, 20, COLOR_TEXT_DIM))
	_stat_box.add_child(grid)


# ---- 开 / 关 ----

## 买下某只猪后的庆祝画面：「XX 已解锁！」
func open_for(id: String) -> void:
	_show(id, true)


## 图鉴里点开某只猪的介绍卡：已解锁的给完整信息，未解锁的是黑影 + ？？？ + 解锁价
func open_detail(id: String) -> void:
	_show(id, false)


func _show(id: String, is_unlock: bool) -> void:
	var t := _pig_type(id)
	if t.is_empty():
		return
	var unlocked := _is_unlocked(id)
	_build_pig(t, not unlocked)
	var label := String(t.get("label", id))
	if is_unlock:
		_title.text = label + "已解锁！"
	elif unlocked:
		_title.text = "%s Lv.%d" % [label, _pig_level(id)]
	else:
		_title.text = "？？？"
	_fill_stats(t, id, unlocked)
	if unlocked:
		_desc_label.text = String(t.get("desc", "这只猪还没写介绍。"))
	else:
		var price := int(t.get("unlock_price", 0))
		_desc_label.text = ("这只猪还没解锁。\n去商店花 ¥%d 买下它，它就会出现在猪群里。" % price) \
			if price > 0 else "这只猪默认拥有，不需要购买。"
	_continue.text = "继续" if is_unlock else "关闭"
	_title.add_theme_color_override(
		"font_color", COLOR_TEXT_GOLD if unlocked else Color(0.62, 0.57, 0.50))
	_closing = false
	_panel.visible = true
	_panel.modulate.a = 1.0
	_play_intro()
	Sound.play("win" if is_unlock else "card")


func _play_intro() -> void:
	if _tween != null:
		_tween.kill()
	# 先把起点摆好再播：每次打开都是同一套入场
	_dim.color.a = 0.0
	_title.modulate.a = 0.0
	_title.position.y = _title_y - 26.0
	_holder.modulate.a = 0.0
	_holder.scale = Vector2(0.55, 0.55)
	_right_col.modulate.a = 0.0
	_right_col.position.x = CARD_X + 44.0
	_continue.modulate.a = 0.0

	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_dim, "color:a", 0.93, 0.22)
	_tween.tween_property(_title, "modulate:a", 1.0, 0.26).set_delay(0.04)
	_tween.tween_property(_title, "position:y", _title_y, 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.04)
	_tween.tween_property(_holder, "modulate:a", 1.0, 0.24).set_delay(0.08)
	_tween.tween_property(_holder, "scale", Vector2.ONE, 0.44) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.08)
	_tween.tween_property(_right_col, "modulate:a", 1.0, 0.28).set_delay(0.24)
	_tween.tween_property(_right_col, "position:x", CARD_X, 0.32) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.24)
	_tween.tween_property(_continue, "modulate:a", 1.0, 0.24).set_delay(0.44)


func close_panel() -> void:
	if _panel == null or not _panel.visible or _closing:
		return
	_closing = true
	Sound.play("click")
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_panel, "modulate:a", 0.0, 0.14)
	_tween.tween_callback(_finish_close)


func _finish_close() -> void:
	_panel.visible = false
	_panel.modulate.a = 1.0
	_closing = false
	if _pig != null and is_instance_valid(_pig):
		_pig.queue_free()
		_pig = null
	_sync_main_cursor()


func is_panel_open() -> bool:
	return _panel != null and _panel.visible


func _sync_main_cursor() -> void:
	if _main != null and _main.has_method("sync_cursor"):
		_main.call("sync_cursor")


func _process(delta: float) -> void:
	if _panel == null or not _panel.visible:
		return
	_t += delta
	# 猪：左右缓慢摆头 + 轻微上下浮动；放射光缓慢旋转
	_pivot.rotation.y = deg_to_rad(-16.0 + sin(_t * 1.3) * 24.0)
	_pivot.position.y = sin(_t * 2.0) * 0.05
	_glow_mat.set_shader_parameter("spin", _t * 0.22)


func _unhandled_input(event: InputEvent) -> void:
	if _panel == null or not _panel.visible or _closing:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_ENTER \
				or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE:
			close_panel()
			get_viewport().set_input_as_handled()


## 点弹窗外面的压暗遮罩：遮罩会吞掉点击（不让点穿到后面的图鉴/商店），补一声轻响别让点击无声
func _on_dim_gui_input(event: InputEvent) -> void:
	if _panel == null or not _panel.visible or _closing:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Sound.play("click", 0.85, 0.35)
