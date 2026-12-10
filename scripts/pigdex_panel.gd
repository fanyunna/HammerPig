extends CanvasLayer
## 猪图鉴（独立 CanvasLayer）：直接复用商店那套 3D 货架（PropShop.tscn），
## 把 balance.json 里**所有**猪种摆上隔间 —— 已解锁的正常显示，未解锁的整只压成黑色剪影。
## 悬停某只猪看 HP 与金币掉落档位；关闭：右上「关闭」按钮，Esc / G 由 main.gd 转发。
## 货架几何（板面 y、隔间范围、横板前沿）全部沿用 shop_panel.gd 实测过的标定值。

const Pig3DScript := preload("res://scripts/pig3d.gd")

# ---- 货架几何：与 shop_panel.gd 同一套实测标定（射线-三角形求交得出） ----
const SHELF_BOARD_Y := [0.25, -0.46, -1.22] # 三层板面顶
const CELL_TOP_Y := [0.86, 0.13, -0.55] # 各隔间上界（上方那块板的下表面）
const SHELF_Z := 0.12 # 靠近板面前区
const TAG_BOARD_Z := 0.5 # 隔板前沿 z
const TAG_BOARD_Y_DROP := 0.06 # 板面顶往下约半块板厚 = 横板竖直面中心
const CELL_CENTER_X := [-1.145, 1.145] # 左 / 右隔间中心（内部 ≈ ∓2.18 ~ ∓0.11）
# 一个隔间里放几只猪时的横向偏移：隔间宽约 2.07，最多排 3 只
const SLOT_OFFSETS := {
	1: [0.0],
	2: [-0.52, 0.52],
	3: [-0.68, 0.0, 0.68],
}
const PIG_TARGET_HEIGHT := 0.40 # 按包围盒高度归一化，保证各猪种视觉大小一致

# ---- 配色：与商店面板统一 ----
const COLOR_TEXT_LIGHT := Color(0.92, 0.88, 0.82)
const COLOR_TEXT_GOLD := Color(0.96, 0.78, 0.25)
const COLOR_TIP_BG := Color(0.12, 0.09, 0.07, 0.97)
const COLOR_TIP_BORDER := Color(0.72, 0.55, 0.12)

var _main: Node = null
var _font: FontFile = null
var _silhouette_mat: StandardMaterial3D
# 每只陈列猪：{id, node, type, row, col, rect, name_label, tag_label}
var _pigs: Array = []
var _tooltip: PanelContainer
var _tip_title: Label
var _tip_desc: Label

@onready var panel: Control = $PigdexPanel
@onready var close_button: Button = $PigdexPanel/CloseButton


func _ready() -> void:
	_main = get_parent() # main.gd 是根节点，动态访问 unlocked_pig_ids / settings
	if FileAccess.file_exists("res://assets/fonts/SmileySans-Oblique.ttf"):
		_font = FontFile.new()
		if _font.load_dynamic_font("res://assets/fonts/SmileySans-Oblique.ttf") != OK:
			_font = null
	# 未解锁猪的黑色剪影材质：纯黑 + 一点点高光，让轮廓在深色木板上还读得出来
	_silhouette_mat = StandardMaterial3D.new()
	_silhouette_mat.albedo_color = Color(0.015, 0.012, 0.012)
	_silhouette_mat.roughness = 0.62
	_silhouette_mat.metallic = 0.0
	_silhouette_mat.metallic_specular = 0.25

	close_button.pressed.connect(close_panel)
	_build_header()
	_build_tooltip()
	_build_shelf()


## 标题 + 说明文字（代码建，省得在 tscn 里逐个配字体）
func _build_header() -> void:
	var title := Label.new()
	title.text = "猪 图 鉴"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", COLOR_TEXT_GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 40.0
	title.offset_bottom = 86.0
	if _font != null:
		title.add_theme_font_override("font", _font)
	panel.add_child(title)
	var hint := Label.new()
	hint.text = "鼠标移到小猪上查看 HP 与金币掉落 · 未解锁的是黑色剪影，去商店购买后点亮"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(0.79, 0.66, 0.47))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint.offset_top = 88.0
	hint.offset_bottom = 112.0
	if _font != null:
		hint.add_theme_font_override("font", _font)
	panel.add_child(hint)


## 把所有猪种摆上货架：6 个隔间（三层 × 左右）按顺序填，多的塞进前面的隔间。
func _build_shelf() -> void:
	var prop_shop: Node3D = get_node_or_null("PigdexPanel/ShelfViewport/Viewport/PropShop")
	if prop_shop == null:
		return
	# 货架场景自带的旧存钱罐陈列（ShelfLeft / ShelfRight）用不上，撤掉
	for node_name in ["ShelfLeft", "ShelfRight"]:
		var old: Node = prop_shop.get_node_or_null(node_name)
		if old:
			old.queue_free()
	var types: Array = _pig_types()
	if types.is_empty():
		return
	var cam: Camera3D = prop_shop.get_node_or_null("ShopCamera")
	var shelf := Node3D.new()
	shelf.name = "DexShelf"
	prop_shop.add_child(shelf)

	# 隔间顺序：顶层左→右，再中层、底层；每格先放 1 只，多出来的从第一格开始补
	var cell_count := SHELF_BOARD_Y.size() * CELL_CENTER_X.size()
	var per_cell: Array = []
	for i in range(cell_count):
		per_cell.append(0)
	for i in range(types.size()):
		per_cell[i % cell_count] += 1

	var idx := 0
	for cell in range(cell_count):
		var row: int = cell / CELL_CENTER_X.size()
		var col: int = cell % CELL_CENTER_X.size()
		var count: int = per_cell[cell]
		var offsets: Array = SLOT_OFFSETS.get(clampi(count, 1, 3), [0.0])
		for slot in range(count):
			var t: Dictionary = types[idx]
			idx += 1
			var id := String(t.get("id", "piggy"))
			var pig: Node3D = Pig3DScript.make_display_model(t)
			pig.name = "DexPig_" + id
			shelf.add_child(pig)
			var aabb := _visible_aabb(pig)
			var size_y: float = aabb.size.y if aabb.size.y > 0.0 else 1.926
			var s: float = PIG_TARGET_HEIGHT / size_y
			pig.scale = Vector3.ONE * s
			pig.position = Vector3(
				float(CELL_CENTER_X[col]) + float(offsets[mini(slot, offsets.size() - 1)]),
				float(SHELF_BOARD_Y[row]) - aabb.position.y * s, # 包围盒底面正好落在板面顶
				SHELF_Z)
			_pigs.append({
				"id": id,
				"node": pig,
				"type": t,
				"row": row,
				"col": col,
				"rect": Rect2(),
				"name_label": null,
				"tag_label": null,
			})
	if cam != null:
		call_deferred("_build_labels", cam)


func _pig_types() -> Array:
	if _main != null:
		var from_main: Variant = _main.get("settings")
		if from_main is Dictionary:
			var arr: Array = (from_main as Dictionary).get("pig_types", [])
			if not arr.is_empty():
				return arr
	var file := FileAccess.open("res://data/balance.json", FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return (parsed as Dictionary).get("pig_types", [])
	return []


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


## 名字牌（猪头顶）+ 状态牌（隔板前沿横板）+ 悬停命中区，都按相机投影定位。
func _build_labels(cam: Camera3D) -> void:
	for entry: Dictionary in _pigs:
		var pig: Node3D = entry["node"]
		if not is_instance_valid(pig):
			continue
		var row: int = entry["row"]
		var px: float = pig.global_position.x
		# 状态牌：贴在所属那层横板前沿
		var tag_sp := cam.unproject_position(Vector3(
			px, float(SHELF_BOARD_Y[row]) - TAG_BOARD_Y_DROP, TAG_BOARD_Z))
		entry["tag_label"] = _add_tag(tag_sp)
		# 名字牌：贴在猪头顶上方，但不许顶出本隔间（否则会压到上一层横板的状态牌）
		var aabb := _visible_aabb(pig)
		var top_sp := cam.unproject_position(Vector3(
			px, pig.global_position.y + (aabb.position.y + aabb.size.y) * pig.scale.y + 0.05, SHELF_Z))
		var cell_top_y := cam.unproject_position(Vector3(px, float(CELL_TOP_Y[row]), SHELF_Z)).y
		var name_label := _add_name(top_sp)
		# 隔间顶部那条横板上还挂着上一层的状态牌，名字牌至少要让开一段
		name_label.position.y = maxf(name_label.position.y, cell_top_y + 8.0)
		entry["name_label"] = name_label
		# 悬停命中区：模型屏幕投影，再按隔间上下界裁剪（翅膀猪这类包围盒偏大的不压邻格）
		var rect: Rect2 = _screen_rect_of(pig, cam).grow(4.0)
		var cell_top := cell_top_y
		var cell_bottom := cam.unproject_position(Vector3(px, float(SHELF_BOARD_Y[row]), SHELF_Z)).y
		rect.position.y = maxf(rect.position.y, cell_top)
		rect.size.y = minf(rect.end.y, cell_bottom) - rect.position.y
		entry["rect"] = rect
	_refresh_states()


func _add_tag(center: Vector2) -> Label:
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.04, 0.95)
	sb.set_corner_radius_all(3)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.44, 0.34, 0.17)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	tag.add_theme_stylebox_override("panel", sb)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.88, 0.84, 0.74))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font != null:
		label.add_theme_font_override("font", _font)
	tag.add_child(label)
	panel.add_child(tag)
	tag.reset_size()
	tag.position = Vector2(center.x - tag.size.x * 0.5, center.y - tag.size.y * 0.5)
	return label


func _add_name(center: Vector2) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 17)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font != null:
		label.add_theme_font_override("font", _font)
	panel.add_child(label)
	label.reset_size()
	label.position = Vector2(center.x - label.size.x * 0.5, center.y - label.size.y)
	return label


## 按当前解锁状态刷新：已解锁正常显示，未解锁整只压成黑色剪影。
func _refresh_states() -> void:
	var unlocked: Array = []
	if _main != null:
		unlocked = _main.get("unlocked_pig_ids")
	for entry: Dictionary in _pigs:
		var id := String(entry["id"])
		var is_unlocked: bool = unlocked.has(id)
		var pig: Node3D = entry["node"]
		if is_instance_valid(pig):
			_set_silhouette(pig, not is_unlocked)
		var tag: Label = entry["tag_label"]
		if tag != null and is_instance_valid(tag):
			tag.text = "已拥有" if is_unlocked else "已锁定"
		var name_label: Label = entry["name_label"]
		if name_label != null and is_instance_valid(name_label):
			var t: Dictionary = entry["type"]
			name_label.text = String(t.get("label", id)) if is_unlocked else "？？？"
			name_label.add_theme_color_override(
				"font_color", COLOR_TEXT_GOLD if is_unlocked else Color(0.45, 0.4, 0.35))


func _set_silhouette(pig: Node3D, on: bool) -> void:
	for mi in pig.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		if mesh == null:
			continue
		mesh.material_override = _silhouette_mat if on else null


func _screen_rect_of(item: Node3D, cam: Camera3D) -> Rect2:
	var world_aabb := AABB()
	var first := true
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		world_aabb = b if first else world_aabb.merge(b)
		first = false
	var rect := Rect2()
	first = true
	for i in 8:
		var corner := Vector3(
			world_aabb.position.x + world_aabb.size.x * float(i & 1),
			world_aabb.position.y + world_aabb.size.y * float((i >> 1) & 1),
			world_aabb.position.z + world_aabb.size.z * float((i >> 2) & 1))
		var sp := cam.unproject_position(corner)
		if first:
			rect = Rect2(sp, Vector2.ZERO)
			first = false
		else:
			rect = rect.expand(sp)
	return rect


# ---- 悬停提示：HP + 金币掉落档位 ----

func _build_tooltip() -> void:
	_tooltip = PanelContainer.new()
	_tooltip.name = "DexTooltip"
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_TIP_BG
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = COLOR_TIP_BORDER
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	_tooltip.add_theme_stylebox_override("panel", sb)
	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_tip_title = Label.new()
	_tip_title.add_theme_font_size_override("font_size", 20)
	_tip_title.add_theme_color_override("font_color", COLOR_TEXT_GOLD)
	_tip_desc = Label.new()
	_tip_desc.add_theme_font_size_override("font_size", 16)
	_tip_desc.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
	_tip_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_desc.custom_minimum_size = Vector2(280, 0)
	if _font != null:
		_tip_title.add_theme_font_override("font", _font)
		_tip_desc.add_theme_font_override("font", _font)
	vbox.add_child(_tip_title)
	vbox.add_child(_tip_desc)
	_tooltip.add_child(vbox)
	_tooltip.visible = false
	panel.add_child(_tooltip) # 最后加入 → 画在最上层


func _tip_text(entry: Dictionary) -> Array:
	var id := String(entry["id"])
	var t: Dictionary = entry["type"]
	var unlocked: Array = []
	if _main != null:
		unlocked = _main.get("unlocked_pig_ids")
	var title := String(t.get("label", id))
	if not unlocked.has(id):
		var price := int(t.get("unlock_price", 0))
		var desc := "未解锁 · 去商店购买后加入猪群"
		if price > 0:
			desc += "\n解锁价 ¥" + str(price)
		return ["？？？", desc]
	var hp := int(t.get("hp", 2))
	var lines: PackedStringArray = ["HP " + str(hp)]
	var drops: Array = []
	if _main != null and _main.has_method("pig_coin_drops"):
		drops = _main.call("pig_coin_drops", t)
	if drops.is_empty():
		lines.append("金币掉落：固定 ¥" + str(int(t.get("value", 10))))
	else:
		lines.append("金币掉落：")
		for d: Dictionary in drops:
			var lo := int(d.get("min", 0))
			var hi := int(d.get("max", lo))
			var pct := int(round(float(d.get("chance", 0.0)) * 100.0))
			var coins := int(d.get("coins", 3))
			lines.append("  ¥%d~%d  ·  %d%%  ·  %d 枚" % [lo, hi, pct, coins])
	return [title, "\n".join(lines)]


func _process(_delta: float) -> void:
	if _tooltip == null or not panel.visible:
		return
	var mouse := panel.get_local_mouse_position()
	var hit: Dictionary = {}
	for entry: Dictionary in _pigs:
		if (entry["rect"] as Rect2).has_point(mouse):
			hit = entry
			break
	if hit.is_empty():
		_tooltip.visible = false
		return
	var text := _tip_text(hit)
	_tip_title.text = text[0]
	_tip_desc.text = text[1]
	_tooltip.reset_size()
	var pos: Vector2 = mouse + Vector2(18, 18)
	pos.x = clampf(pos.x, 8.0, panel.size.x - _tooltip.size.x - 8.0)
	pos.y = clampf(pos.y, 8.0, panel.size.y - _tooltip.size.y - 8.0)
	_tooltip.position = pos
	_tooltip.visible = true


# ---- 开关 ----

func open_panel() -> void:
	panel.visible = true
	_refresh_states() # 解锁状态可能在商店里变过，每次打开重新同步
	_sync_main_cursor()


func close_panel() -> void:
	panel.visible = false
	if _tooltip != null:
		_tooltip.visible = false
	# 主场景的 pigdex_open 也要跟着落下去，否则 G/Esc 会被判成「图鉴还开着」
	if _main != null and bool(_main.get("pigdex_open")):
		_main.set("pigdex_open", false)
	_sync_main_cursor()


func is_panel_open() -> bool:
	return panel != null and panel.visible


func _sync_main_cursor() -> void:
	if _main != null and _main.has_method("sync_cursor"):
		_main.call("sync_cursor")
