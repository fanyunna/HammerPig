extends "res://scripts/bag_page_art.gd"
## 「我的背包」页的交互层：在木纹装饰之上填充 9 个格子与右侧详情面板。
## 锤子区 3 格（固定槽位，每把一个）、技能道具区 6 格（同类叠加，右下角显示数量）。
## 点击格子 → 右侧显示预览 / 名称 / 数量 / 技能介绍 / 操作按钮。
## 装备锤子后关闭背包并切换当前手持锤子；使用消耗型道具后数量减一，归零清空格子。

signal close_requested # 请求商店层关闭背包（装备或成功使用后）

const DETAIL_BOX := "BagFrame/BagInner/BagBody/BagRow/DetailPanel/DetailMargin/DetailBox"
const DETAIL_TITLE := DETAIL_BOX + "/DetailTitle"
const DETAIL_SCROLL_BODY := DETAIL_BOX + "/DetailScroll/ScrollBody"
const PREVIEW_FRAME := DETAIL_SCROLL_BODY + "/PreviewFrame"
const ITEM_NAME := DETAIL_SCROLL_BODY + "/ItemName"
const ITEM_COUNT := DETAIL_SCROLL_BODY + "/ItemCount"
const SKILL_HEADING := DETAIL_SCROLL_BODY + "/SkillHeading"
const SKILL_INTRO := DETAIL_SCROLL_BODY + "/SkillIntro"
const USE_BUTTON := DETAIL_BOX + "/UseButton"

const PREVIEW_SIZE := Vector2i(400, 400) # 正方形渲染，选中道具时铺满方形预览框
const SLOT_FONT := 16
const COUNT_FONT := 20
const GOLDEN_METALLIC := 0.25
const GOLDEN_ROUGHNESS := 0.45
const COLOR_GOLD := Color(0.96, 0.78, 0.25)
const COLOR_TEXT := Color(0.97, 0.93, 0.85)
const COLOR_DIM := Color(0.6, 0.55, 0.47)
const COLOR_EMPTY := Color(0.6, 0.55, 0.47, 0.28) # 空格子里的「空」：更透明，不抢视觉
const COLOR_UI_GOLD := Color("#c79a5e") # 与鼠标光标同色：格子名常态金色，选中变白
const COLOR_BAD := Color(0.91, 0.65, 0.64)
const COLOR_OK := Color(0.66, 0.85, 0.56)

var item_system = null # 全局道具管理器（ItemSystem），由商店层注入

var _slot_views: Array = [] # [{panel, name, count, tag, highlight}]
var _selected_kind := "" # "hammer" / "item"
var _selected_index := -1

var _detail_title: Label
var _detail_name: Label
var _detail_count: Label
var _detail_skill_heading: Label
var _detail_intro: Label
var _detail_button: Button
var _detail_notice: Label
var _preview_frame: Panel
var _preview_rect: TextureRect
var _preview_vp: SubViewport
var _preview_pivot: Node3D
var _preview_cam: Camera3D
var _preview_model: Node3D
var _preview_id := ""

# 格子缩略图：单个小视口排队把模型烘成纹理，按道具 id 缓存
var _icon_vp: SubViewport
var _icon_pivot: Node3D
var _icon_cam: Camera3D
var _icon_model: Node3D
var _icon_cache: Dictionary = {} # id → Texture2D
var _icon_queue: Array = [] # [{id, model_path}]
var _icon_pending: Dictionary = {} # 已排队/正在渲染的 id
var _icon_busy := false


func _ready() -> void:
	super() # 先铺木纹底与凹格，再往上放文字与按钮
	_build_slots()
	_build_detail()
	refresh()


## 由商店层注入全局道具管理器
func bind_item_system(sys: Node) -> void:
	item_system = sys
	if item_system != null and not item_system.inventory_changed.is_connected(_on_inventory_changed):
		item_system.inventory_changed.connect(_on_inventory_changed)
	refresh()


func _on_inventory_changed() -> void:
	refresh()


# ---------- 构建 ----------

func _build_slots() -> void:
	for i in range(SLOT_PATHS.size()):
		var panel := get_node_or_null(String(SLOT_PATHS[i])) as Panel
		if panel == null:
			continue
		var kind := "hammer" if i < 3 else "item"
		var index := i if i < 3 else i - 3
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.gui_input.connect(_on_slot_gui_input.bind(kind, index))

		var highlight := Panel.new()
		highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
		highlight.visible = false
		var hi_style := StyleBoxFlat.new()
		hi_style.bg_color = Color(0.96, 0.78, 0.25, 0.1)
		hi_style.set_corner_radius_all(10)
		hi_style.set_border_width_all(3)
		hi_style.border_color = COLOR_GOLD
		highlight.add_theme_stylebox_override("panel", hi_style)
		panel.add_child(highlight)
		highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		panel.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 8.0
		icon.offset_top = 6.0
		icon.offset_right = -8.0
		icon.offset_bottom = -44.0

		var name_label := _make_label("", SLOT_FONT, COLOR_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(name_label)
		name_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		name_label.offset_left = 4.0
		name_label.offset_right = -4.0
		name_label.offset_top = 68.0
		name_label.offset_bottom = -3.0

		var tag := _make_label("", 12, COLOR_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
		tag.visible = false
		tag.add_theme_constant_override("outline_size", 3)
		tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		panel.add_child(tag)
		tag.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		tag.offset_left = 6.0
		tag.offset_top = 2.0
		tag.offset_right = -6.0
		tag.offset_bottom = 22.0

		var count := _make_label("", COUNT_FONT, COLOR_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		count.visible = false
		count.add_theme_constant_override("outline_size", 4)
		count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		panel.add_child(count)
		count.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		count.offset_left = -56.0
		count.offset_top = 1.0
		count.offset_right = -6.0
		count.offset_bottom = 25.0

		_slot_views.append({
			"panel": panel,
			"icon": icon,
			"name": name_label,
			"count": count,
			"tag": tag,
			"highlight": highlight,
		})


func _build_detail() -> void:
	_detail_title = get_node_or_null(DETAIL_TITLE) as Label
	_detail_name = get_node_or_null(ITEM_NAME) as Label
	_detail_count = get_node_or_null(ITEM_COUNT) as Label
	_detail_skill_heading = get_node_or_null(SKILL_HEADING) as Label
	_detail_intro = get_node_or_null(SKILL_INTRO) as Label
	_detail_button = get_node_or_null(USE_BUTTON) as Button
	_preview_frame = get_node_or_null(PREVIEW_FRAME) as Panel

	if _detail_title != null:
		_detail_title.text = "道具详情"
	if _detail_skill_heading != null:
		_detail_skill_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _detail_intro != null:
		_detail_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _preview_frame != null:
		# 与设计图一致：正方形预览框，不随面板拉宽
		_preview_frame.custom_minimum_size = Vector2(120, 120)
		_preview_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var preview_style := StyleBoxFlat.new()
		preview_style.bg_color = Color(0.16, 0.11, 0.07, 0.92)
		preview_style.set_corner_radius_all(10)
		preview_style.set_border_width_all(2)
		preview_style.border_color = Color(0.86, 0.68, 0.33, 0.95)
		_preview_frame.add_theme_stylebox_override("panel", preview_style)
		_preview_rect = TextureRect.new()
		_preview_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_preview_frame.add_child(_preview_rect)
		_preview_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_preview_rect.offset_left = 6.0
		_preview_rect.offset_top = 6.0
		_preview_rect.offset_right = -6.0
		_preview_rect.offset_bottom = -6.0

	if _detail_button != null:
		_detail_button.pressed.connect(_on_detail_button_pressed)
		_detail_button.gui_input.connect(_on_detail_button_gui_input)

	_detail_notice = _make_label("", 18, COLOR_BAD, HORIZONTAL_ALIGNMENT_CENTER)
	_detail_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _detail_button != null and _detail_button.get_parent() != null:
		_detail_button.get_parent().add_child(_detail_notice)

	_clear_detail()


func _make_label(text: String, size: int, color: Color, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


# ---------- 刷新格子 ----------

func refresh() -> void:
	if _slot_views.is_empty():
		return
	if item_system == null:
		_clear_detail()
		return
	# 选中的道具可能已经被使用完：先清空选择，再按最新状态重算高亮
	if _selected_index >= 0 and _entry_at(_selected_kind, _selected_index).is_empty():
		_clear_detail()
	for i in range(3):
		var info: Dictionary = item_system.hammers[i] if i < item_system.hammers.size() else {}
		var view: Dictionary = _slot_views[i]
		var name_label: Label = view["name"]
		var count_label: Label = view["count"]
		var tag: Label = view["tag"]
		var highlight: Panel = view["highlight"]
		var icon: TextureRect = view["icon"]
		var equipped := false
		if info.is_empty():
			name_label.text = "空"
			name_label.add_theme_color_override("font_color", COLOR_EMPTY)
			count_label.visible = false
			tag.visible = false
			icon.texture = null
		else:
			name_label.text = String(info.get("name", "锤子"))
			var sel := _selected_kind == "hammer" and _selected_index == i
			name_label.add_theme_color_override("font_color", Color.WHITE if sel else COLOR_UI_GOLD)
			count_label.visible = false
			equipped = String(info.get("id", "")) == String(item_system.equipped_hammer)
			tag.visible = false # 已装备状态用金色描边高亮表达，避免文字压住缩略图
			_apply_slot_icon(icon, info)
		# 已装备的锤子常亮高亮；选中的格子同样高亮
		highlight.visible = equipped or (_selected_kind == "hammer" and _selected_index == i)
	for j in range(6):
		var info: Dictionary = item_system.skill_items[j] if j < item_system.skill_items.size() else {}
		var view: Dictionary = _slot_views[3 + j]
		var name_label: Label = view["name"]
		var count_label: Label = view["count"]
		var tag: Label = view["tag"]
		var highlight: Panel = view["highlight"]
		var icon: TextureRect = view["icon"]
		if info.is_empty():
			name_label.text = "空"
			name_label.add_theme_color_override("font_color", COLOR_EMPTY)
			count_label.visible = false
			icon.texture = null
		else:
			name_label.text = String(info.get("name", "道具"))
			var sel := _selected_kind == "item" and _selected_index == j
			name_label.add_theme_color_override("font_color", Color.WHITE if sel else COLOR_UI_GOLD)
			count_label.text = "×" + str(int(info.get("count", 1)))
			count_label.visible = true
			_apply_slot_icon(icon, info)
		tag.visible = false
		highlight.visible = _selected_kind == "item" and _selected_index == j

	if _selected_index >= 0:
		_update_detail(_entry_at(_selected_kind, _selected_index))


# ---------- 格子点击 ----------

func _on_slot_gui_input(event: InputEvent, kind: String, index: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_select_slot(kind, index)
	get_viewport().set_input_as_handled()


func _select_slot(kind: String, index: int) -> void:
	var info := _entry_at(kind, index)
	if info.is_empty():
		Sound.play("click")
		_clear_detail()
		refresh()
		return
	_selected_kind = kind
	_selected_index = index
	Sound.play("click")
	_update_detail(info)
	refresh()


# ---------- 详情面板 ----------

func _update_detail(info: Dictionary) -> void:
	if info.is_empty():
		_clear_detail()
		return
	var is_hammer := _selected_kind == "hammer"
	if _detail_title != null:
		_detail_title.text = "锤子详情" if is_hammer else "道具详情"
	if _detail_name != null:
		_detail_name.text = String(info.get("name", "道具"))
	if _detail_count != null:
		_detail_count.visible = not is_hammer
		if not is_hammer:
			_detail_count.text = "数量：" + str(int(info.get("count", 1)))
	if _detail_skill_heading != null:
		var skill := String(info.get("skill", ""))
		_detail_skill_heading.text = ("技能：" + skill) if skill != "" else ""
		_detail_skill_heading.visible = skill != ""
	if _detail_intro != null:
		_detail_intro.text = String(info.get("desc", ""))
	if _detail_notice != null:
		_detail_notice.text = ""
		_detail_notice.visible = false
	if _detail_button != null:
		_detail_button.visible = true
		if is_hammer:
			var equipped: bool = String(info.get("id", "")) == String(item_system.equipped_hammer)
			_detail_button.text = "已装备" if equipped else "装备"
			_detail_button.disabled = equipped
		else:
			_detail_button.text = "使用"
			_detail_button.disabled = int(info.get("count", 0)) <= 0
	_show_preview(String(info.get("model_path", "")), String(info.get("id", "")))


func _clear_detail() -> void:
	_selected_kind = ""
	_selected_index = -1
	if _detail_title != null:
		_detail_title.text = "道具详情"
	if _detail_name != null:
		_detail_name.text = "未选择道具"
	if _detail_count != null:
		_detail_count.visible = false
	if _detail_skill_heading != null:
		_detail_skill_heading.text = ""
		_detail_skill_heading.visible = false
	if _detail_intro != null:
		_detail_intro.text = "点击左侧格子查看道具的预览、数量与技能介绍。"
	if _detail_button != null:
		_detail_button.visible = false
		_detail_button.disabled = true
	if _detail_notice != null:
		_detail_notice.text = ""
		_detail_notice.visible = false
	_clear_preview()


func _entry_at(kind: String, index: int) -> Dictionary:
	if item_system == null or index < 0:
		return {}
	if kind == "hammer":
		if index < item_system.hammers.size():
			return item_system.hammers[index] as Dictionary
		return {}
	if index < item_system.skill_items.size():
		return item_system.skill_items[index] as Dictionary
	return {}


func _on_detail_button_gui_input(event: InputEvent) -> void:
	# 灰掉的按钮（已装备 / 数量为 0）不触发 pressed：点它时补一声否定音
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _detail_button != null and _detail_button.disabled:
		Sound.play("deny")


func _on_detail_button_pressed() -> void:
	if item_system == null:
		return
	var info := _entry_at(_selected_kind, _selected_index)
	if info.is_empty():
		return
	var id := String(info.get("id", ""))
	if _selected_kind == "hammer":
		if String(item_system.equipped_hammer) == id:
			Sound.play("click", 0.95, 0.6)
			return
		if item_system.equip_hammer(id):
			Sound.play("click")
			refresh()
			close_requested.emit() # 装备后关闭背包，当前手持锤子已切换
		return
	var result: Dictionary = item_system.use_item(id)
	if not bool(result.get("ok", false)):
		Sound.play("deny") # 使用失败（与 ItemSystem._fail 同帧去重）
		if _detail_notice != null:
			_detail_notice.text = String(result.get("reason", "无法使用"))
			_detail_notice.add_theme_color_override("font_color", COLOR_BAD)
			_detail_notice.visible = true
		return
	refresh()
	close_requested.emit() # 使用后关闭背包，效果由全局管理器继续


# ---------- 格子缩略图 ----------

## 有缓存就直接贴；没有就排进烘焙队列（按 id 缓存，同类道具只渲染一次）
func _apply_slot_icon(icon: TextureRect, info: Dictionary) -> void:
	var id := String(info.get("id", ""))
	var cached: Variant = _icon_cache.get(id)
	if cached is Texture2D:
		icon.texture = cached
		return
	icon.texture = null
	_request_icon(id, String(info.get("model_path", "")))


func _request_icon(id: String, model_path: String) -> void:
	if id == "" or model_path == "" or _icon_cache.has(id) or _icon_pending.has(id):
		return
	if DisplayServer.get_name().contains("headless"):
		return # headless 没有真实像素，跳过烘焙（不影响逻辑）
	_icon_pending[id] = true
	_icon_queue.append({"id": id, "model_path": model_path})
	_pump_icon_queue()


func _pump_icon_queue() -> void:
	if _icon_busy or _icon_queue.is_empty() or not is_inside_tree():
		return
	_icon_busy = true
	var job: Dictionary = _icon_queue.pop_front()
	await _render_icon(String(job["id"]), String(job["model_path"]))
	_icon_pending.erase(String(job["id"]))
	_icon_busy = false
	if is_inside_tree():
		refresh() # 烘好一张立刻回填对应格子
	_pump_icon_queue()


func _render_icon(id: String, model_path: String) -> void:
	_ensure_icon_viewport()
	if _icon_vp == null:
		return
	if is_instance_valid(_icon_model):
		_icon_model.visible = false
		_icon_model.queue_free() # 正在渲染的模型不能立即 free：材质还在渲染队列里
		_icon_model = null
	var packed: Resource = load(model_path)
	if packed is PackedScene:
		var model: Node = (packed as PackedScene).instantiate()
		if model is Node3D:
			_icon_model = model as Node3D
			_icon_pivot.add_child(_icon_model)
			if id == "golden":
				_tune_golden(_icon_model)
		else:
			model.free()
	if _icon_model == null:
		return
	_frame_camera(_icon_model, _icon_cam, 0.92) # 格子小图取景更满，缩略图里的道具更大
	_icon_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var tex := _icon_vp.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		return
	# 面板隐藏时可能渲染成空图：不写缓存，等下次刷新（切到背包页）再试
	var has_pixels := false
	for byte in img.get_data():
		if byte != 0:
			has_pixels = true
			break
	if not has_pixels:
		return
	_icon_cache[id] = ImageTexture.create_from_image(img)


func _ensure_icon_viewport() -> void:
	if _icon_vp != null:
		return
	_icon_vp = SubViewport.new()
	_icon_vp.name = "BagSlotIcons"
	_icon_vp.size = Vector2i(160, 160)
	_icon_vp.transparent_bg = true
	_icon_vp.own_world_3d = true
	_icon_vp.handle_input_locally = false
	_icon_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_icon_vp)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.83, 0.79)
	env.ambient_light_energy = 0.75
	env_node.environment = env
	_icon_vp.add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42, -38, 0)
	key_light.light_energy = 1.3
	_icon_vp.add_child(key_light)

	var fill := OmniLight3D.new()
	fill.position = Vector3(-2.2, 1.4, 2.2)
	fill.light_energy = 0.6
	fill.omni_range = 9.0
	_icon_vp.add_child(fill)

	_icon_pivot = Node3D.new()
	_icon_vp.add_child(_icon_pivot)

	_icon_cam = Camera3D.new()
	_icon_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_icon_vp.add_child(_icon_cam)


# ---------- 详情预览（独立 SubViewport） ----------

func _ensure_preview() -> void:
	if _preview_vp != null or _preview_rect == null:
		return
	_preview_vp = SubViewport.new()
	_preview_vp.name = "BagPreview"
	_preview_vp.size = PREVIEW_SIZE
	_preview_vp.transparent_bg = true
	_preview_vp.own_world_3d = true
	_preview_vp.handle_input_locally = false
	_preview_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_preview_vp)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.83, 0.79)
	env.ambient_light_energy = 0.7
	env_node.environment = env
	_preview_vp.add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42, -38, 0)
	key_light.light_energy = 1.3
	_preview_vp.add_child(key_light)

	var fill := OmniLight3D.new()
	fill.position = Vector3(-2.2, 1.4, 2.2)
	fill.light_energy = 0.55
	fill.omni_range = 9.0
	_preview_vp.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-25, 140, 0)
	rim.light_energy = 0.7
	rim.light_color = Color(1.0, 0.9, 0.78)
	_preview_vp.add_child(rim)

	_preview_pivot = Node3D.new()
	_preview_vp.add_child(_preview_pivot)

	_preview_cam = Camera3D.new()
	_preview_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_preview_vp.add_child(_preview_cam)
	_preview_rect.texture = _preview_vp.get_texture()


func _show_preview(model_path: String, item_id: String) -> void:
	# 同一个道具反复刷新详情时不要重复建/删模型：立即 free 正在渲染的模型会触发材质警告
	if item_id == _preview_id and is_instance_valid(_preview_model):
		return
	_ensure_preview()
	if _preview_vp == null:
		return
	if is_instance_valid(_preview_model):
		_preview_model.visible = false
		_preview_model.queue_free()
		_preview_model = null
	_preview_id = item_id
	if model_path != "":
		var packed: Resource = load(model_path)
		if packed is PackedScene:
			var model: Node = (packed as PackedScene).instantiate()
			if model is Node3D:
				_preview_model = model as Node3D
				_preview_pivot.add_child(_preview_model)
				if item_id == "golden":
					_tune_golden(_preview_model)
			else:
				model.free()
	_frame_preview()
	_preview_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _clear_preview() -> void:
	_preview_id = ""
	if is_instance_valid(_preview_model):
		_preview_model.visible = false
		_preview_model.queue_free()
		_preview_model = null
	if _preview_vp != null:
		_preview_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _frame_preview() -> void:
	_frame_camera(_preview_model, _preview_cam)


## 按模型包围盒自动取景：正交相机 + 略偏右上的正面视角（预览与格子缩略图共用）
func _frame_camera(model: Node3D, cam: Camera3D, margin := 1.12) -> void:
	if cam == null:
		return
	var box := AABB()
	var first := true
	if is_instance_valid(model):
		for vi in model.find_children("*", "VisualInstance3D", true, false):
			var inst := vi as VisualInstance3D
			var b: AABB = inst.global_transform * inst.get_aabb()
			box = b if first else box.merge(b)
			first = false
	if first:
		box = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	var center := box.get_center()
	var max_dim := maxf(maxf(box.size.x, box.size.y), box.size.z)
	cam.size = max_dim * margin
	var dir := Vector3(0.42, 0.26, 1.0).normalized()
	cam.position = center + dir * (max_dim * 3.0 + 1.0)
	cam.look_at(center, Vector3.UP)
	cam.near = 0.05
	cam.far = 64.0


## 黄金锤纯金属材质在无反射场景会发黑：压金属度 + 收粗糙度（与货架一致）
func _tune_golden(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var tuned: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				tuned.metallic = GOLDEN_METALLIC
				tuned.roughness = GOLDEN_ROUGHNESS
				mi.set_surface_override_material(i, tuned)
