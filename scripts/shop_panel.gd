extends CanvasLayer
## 右上角悬浮 Shop 按钮 + 全屏商店总面板（ShopPanel）。
## 顶部标签固定顺序：我的背包、道具商店，默认选中「道具商店」，选中标签黄色高亮。
## 两个完全独立的页面：道具商店页持有独立 PropShop（SubViewport + 独立 3D 世界）与货架陈列；
## 我的背包页：锤子区 3 格 + 技能道具区 6 格 + 右侧详情面板（当前为静态外观）。
## 关闭方式：悬浮按钮切换、右上角 ✕ 按钮、Esc / T 键。
## 购买：点击任意货架商品弹介绍卡，卡内「购买」按 meta 价格从宿主 main.score 扣款（左货架锤子限购一次）。

enum Tab { PIGGY_BANK, PROP_SHOP }

# ---- 配色（深色外围背景 + 黄色选中高亮） ----
const COLOR_PANEL_BG := Color(0.07, 0.06, 0.05)
const COLOR_TAB_NORMAL := Color(0.17, 0.14, 0.1)
const COLOR_TAB_HOVER := Color(0.26, 0.21, 0.15)
const COLOR_TAB_SELECTED := Color(0.96, 0.78, 0.25) # 黄色高亮
const COLOR_BUTTON_BG := Color(0.16, 0.12, 0.09, 0.94)
const COLOR_BUTTON_HOVER := Color(0.26, 0.2, 0.14, 0.96)
const COLOR_BUTTON_PRESSED := Color(0.1, 0.08, 0.06, 0.96)
const COLOR_BORDER := Color(0.55, 0.42, 0.25)
const COLOR_TEXT_LIGHT := Color(0.92, 0.88, 0.82)
const COLOR_TEXT_DARK := Color(0.18, 0.13, 0.07) # 黄底上的深色文字

# ---- 左侧技能锤介绍卡 ----
const HAMMER_CARD_BG := Color(0.11, 0.085, 0.06, 0.98)
const HAMMER_CARD_BORDER := Color(0.72, 0.55, 0.12)
const HAMMER_CARD_GOLD := Color(0.96, 0.78, 0.25)
const HAMMER_CARD_DESC := Color(0.85, 0.79, 0.68)
const HAMMER_CARD_FONT := "res://assets/fonts/NotoSansSC.ttf"
const HAMMER_PREVIEW_SIZE := Vector2i(600, 340)
# 黄金锤是纯金属材质，无环境反射时会发黑；预览视口沿用左货架那套金属度 / 粗糙度
const GOLDEN_PREVIEW_METALLIC := 0.25
const GOLDEN_PREVIEW_ROUGHNESS := 0.45

var _current_tab: Tab = Tab.PROP_SHOP

# 左右货架商品的点击区域与技能介绍卡
var _hammer_rects: Array = [] # 左货架锤子 [{rect: Rect2, node: Node3D}]
var _item_rects: Array = [] # 右货架技能道具 [{rect: Rect2, node: Node3D}]
var _card_layer: Control
var _card_title: Label
var _card_price: Label
var _card_skill: Label
var _card_desc: Label
var _card_buy: Button
var _card_notice: Label
var _card_preview: TextureRect
var _card_item: Node3D = null # 当前卡片对应的商品节点（购买时读 meta 定价）
var item_system = null # 全局道具管理器：库存 / 购买校验 / 限时效果
var _bag_page = null # 我的背包页（bag_page.gd）
var _preview_vp: SubViewport
var _preview_pivot: Node3D
var _preview_cam: Camera3D
var _preview_model: Node3D
var _card_font_bold: Font
var _card_font_semibold: Font # 介绍 / 提示等正文用：比常规略粗，但不至于像标题那样重
var _host: Node = null # 宿主节点（main.gd），余额取 host.score

var _tab_normal: StyleBoxFlat
var _tab_hover: StyleBoxFlat
var _tab_selected: StyleBoxFlat
var _btn_normal: StyleBoxFlat
var _btn_hover: StyleBoxFlat
var _btn_pressed: StyleBoxFlat

@onready var shop_button: Button = $ShopButton
@onready var shop_panel: Control = $ShopPanel
@onready var tab_piggy_bank: Button = $ShopPanel/TabBar/TabPiggyBank
@onready var tab_prop_shop: Button = $ShopPanel/TabBar/TabPropShop
@onready var piggy_bank_page: Control = $ShopPanel/Pages/PiggyBankPage
@onready var prop_shop_page: Control = $ShopPanel/Pages/PropShopPage
@onready var close_button: Button = $ShopPanel/CloseButton


func _ready() -> void:
	_host = get_parent() # ShopLayer 的父节点就是挂 main.gd 的根节点
	item_system = _host.get_node_or_null("ItemSystem")
	_build_styles()
	_apply_round_button_styles()
	shop_button.hide() # 去掉右上角浮动店铺图标：商店统一从顶栏「商店」/T 键进入

	shop_button.pressed.connect(toggle_panel)
	close_button.pressed.connect(close_panel)
	tab_piggy_bank.pressed.connect(_select_tab.bind(Tab.PIGGY_BANK))
	tab_prop_shop.pressed.connect(_select_tab.bind(Tab.PROP_SHOP))

	# 背包页：注入全局道具管理器；装备 / 使用成功后由它请求关闭面板
	_bag_page = get_node_or_null("ShopPanel/Pages/PiggyBankPage")
	if _bag_page != null:
		if _bag_page.has_method("bind_item_system"):
			_bag_page.bind_item_system(item_system)
		if not _bag_page.close_requested.is_connected(close_panel):
			_bag_page.close_requested.connect(close_panel)

	_select_tab(Tab.PROP_SHOP) # 默认选中「道具商店」
	_build_item_card()


## 左键点击货架上的锤子 / 技能道具 → 弹出技能介绍卡
func _input(event: InputEvent) -> void:
	if not shop_panel.visible or _card_layer == null or _card_layer.visible:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or not prop_shop_page.visible:
		return
	# 事件坐标（视口空间）→ 面板局部坐标，避免依赖当前鼠标位置
	var point: Vector2 = shop_panel.get_global_transform_with_canvas().affine_inverse() * mb.position
	var item := _hammer_at(point)
	if item == null:
		item = _item_at(point)
	if item == null:
		return
	_open_item_card(item)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not shop_panel.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			# 介绍卡优先关闭，其次才关整个商店面板
			if _card_layer != null and _card_layer.visible:
				_close_item_card()
			else:
				close_panel()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_T:
			close_panel()
			get_viewport().set_input_as_handled()


func toggle_panel() -> void:
	if shop_panel.visible:
		close_panel()
	else:
		open_panel()


## 商店面板是否盖在游戏上：main.sync_cursor 用它决定要不要把系统箭头还回来
func is_panel_open() -> bool:
	return shop_panel != null and shop_panel.visible


func open_panel() -> void:
	shop_panel.visible = true


func close_panel() -> void:
	_close_item_card()
	shop_panel.visible = false


func _select_tab(tab: Tab) -> void:
	_current_tab = tab
	_close_item_card()
	# 两个完全独立的页面：各自的 SubViewport 各自显示/隐藏。
	piggy_bank_page.visible = tab == Tab.PIGGY_BANK
	prop_shop_page.visible = tab == Tab.PROP_SHOP
	if tab == Tab.PIGGY_BANK and _bag_page != null and _bag_page.has_method("refresh"):
		_bag_page.refresh() # 打开背包时按最新库存重填格子
	_refresh_tab_styles()


# ---- 样式 ----

func _build_styles() -> void:
	_tab_normal = _make_style(COLOR_TAB_NORMAL, 10, COLOR_BORDER, 1)
	_tab_hover = _make_style(COLOR_TAB_HOVER, 10, COLOR_BORDER, 1)
	_tab_selected = _make_style(COLOR_TAB_SELECTED, 10, Color(0.72, 0.55, 0.12), 2)
	_btn_normal = _make_style(COLOR_BUTTON_BG, 12, COLOR_BORDER, 2)
	_btn_hover = _make_style(COLOR_BUTTON_HOVER, 12, COLOR_BORDER, 2)
	_btn_pressed = _make_style(COLOR_BUTTON_PRESSED, 12, COLOR_BORDER, 2)


func _make_style(bg: Color, corner: int, border_color: Color, border_width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(corner)
	sb.set_border_width_all(border_width)
	sb.border_color = border_color
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


func _apply_round_button_styles() -> void:
	# Shop 按钮：圆角正方形图标按钮，小内边距让图标尽量占满；继续按钮保留文字边距
	_apply_button_styles(shop_button, 4.0, 4.0, 16)
	_apply_button_styles(close_button, 6.0, 4.0, 12)


func _apply_button_styles(btn: Button, margin_h: float, margin_v: float, corner: int) -> void:
	var styles: Array = [_btn_normal, _btn_hover, _btn_pressed]
	var states: Array = ["normal", "hover", "pressed"]
	for i: int in styles.size():
		var sb: StyleBoxFlat = styles[i].duplicate()
		sb.set_corner_radius_all(corner)
		sb.content_margin_left = margin_h
		sb.content_margin_right = margin_h
		sb.content_margin_top = margin_v
		sb.content_margin_bottom = margin_v
		btn.add_theme_stylebox_override(states[i], sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", COLOR_TEXT_LIGHT)


func _refresh_tab_styles() -> void:
	var tabs: Array = [[tab_piggy_bank, Tab.PIGGY_BANK], [tab_prop_shop, Tab.PROP_SHOP]]
	for pair: Array in tabs:
		var btn: Button = pair[0]
		var selected: bool = pair[1] == _current_tab
		btn.add_theme_stylebox_override("normal", _tab_selected if selected else _tab_normal)
		btn.add_theme_stylebox_override("hover", _tab_selected if selected else _tab_hover)
		btn.add_theme_stylebox_override("pressed", _tab_selected if selected else _tab_hover)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var font_color := COLOR_TEXT_DARK if selected else COLOR_TEXT_LIGHT
		btn.add_theme_color_override("font_color", font_color)
		btn.add_theme_color_override("font_hover_color", font_color)
		btn.add_theme_color_override("font_pressed_color", font_color)


# 把道具的世界包围盒 8 个角反投影到屏幕，取外接矩形作为点击区域
func _screen_rect_of(item: Node3D, cam: Camera3D) -> Rect2:
	var world_aabb: AABB
	var first := true
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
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


## 左右货架商品共用的介绍卡（名称 / 预览 / 价格 / 技能 / 介绍 / 购买）
func _build_item_card() -> void:
	_load_card_fonts()

	# 全屏遮罩：挡住背后的点击，点空白处关闭卡片
	_card_layer = Control.new()
	_card_layer.name = "ItemSkillCard"
	_card_layer.z_index = 30
	_card_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_layer.visible = false
	shop_panel.add_child(_card_layer)
	_card_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_layer.gui_input.connect(_on_card_layer_input)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = HAMMER_CARD_BG
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(2)
	sb.border_color = HAMMER_CARD_BORDER
	sb.content_margin_left = 30.0
	sb.content_margin_right = 30.0
	sb.content_margin_top = 24.0
	sb.content_margin_bottom = 24.0
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 18
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	# 统一布局：名称（放大加粗）→ 锤子外观 → 价格 → 技能介绍 → 购买按钮
	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	_card_title = _make_card_label("", 36, HAMMER_CARD_GOLD, _card_font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_card_title)

	_card_preview = TextureRect.new()
	_card_preview.custom_minimum_size = Vector2(440, 250)
	_card_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vbox.add_child(_card_preview)

	_card_price = _make_card_label("", 30, Color("#f2c14e"), _card_font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_card_price)

	_card_skill = _make_card_label("", 22, Color("#ffd58a"), _card_font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_card_skill)

	_card_desc = _make_card_label("", 20, HAMMER_CARD_DESC, _card_font_semibold, HORIZONTAL_ALIGNMENT_LEFT)
	_card_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_desc.custom_minimum_size = Vector2(440, 0)
	vbox.add_child(_card_desc)

	_card_buy = Button.new()
	_card_buy.text = "购买"
	_card_buy.custom_minimum_size = Vector2(240, 54)
	_card_buy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_card_buy.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_card_button(_card_buy)
	_card_buy.pressed.connect(_on_card_buy_pressed)
	vbox.add_child(_card_buy)

	_card_notice = _make_card_label("", 21, Color("#a9d98f"), _card_font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_card_notice)


func _load_card_fonts() -> void:
	var file := FontFile.new()
	if file.load_dynamic_font(HAMMER_CARD_FONT) != OK:
		return
	var bold := FontVariation.new()
	bold.base_font = file
	bold.variation_embolden = 0.7 # 名称 / 技能标题加粗
	_card_font_bold = bold
	var semibold := FontVariation.new()
	semibold.base_font = file
	semibold.variation_embolden = 0.55 # 介绍正文：放大后略加粗，保证在暗底上够清楚
	_card_font_semibold = semibold


func _make_card_label(text: String, size: int, color: Color, font: Font, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if font != null:
		label.add_theme_font_override("font", font)
	return label


func _style_card_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _make_style(Color(0.42, 0.25, 0.09), 10, Color(0.72, 0.55, 0.12), 2))
	btn.add_theme_stylebox_override("hover", _make_style(Color(0.54, 0.33, 0.12), 10, Color(0.96, 0.78, 0.25), 2))
	btn.add_theme_stylebox_override("pressed", _make_style(Color(0.34, 0.2, 0.07), 10, Color(0.72, 0.55, 0.12), 2))
	btn.add_theme_stylebox_override("disabled", _make_style(Color(0.24, 0.2, 0.15), 10, Color(0.45, 0.38, 0.26), 2))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", Color("#ffe5ad"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color("#ffe5ad"))
	btn.add_theme_color_override("font_disabled_color", Color("#a49a86"))
	btn.add_theme_font_size_override("font_size", 24)
	if _card_font_bold != null:
		btn.add_theme_font_override("font", _card_font_bold)


func _hammer_at(point: Vector2) -> Node3D:
	if _hammer_rects.is_empty():
		_build_shelf_rects("ShelfLeft", _hammer_rects)
	for entry: Dictionary in _hammer_rects:
		if (entry["rect"] as Rect2).has_point(point):
			return entry["node"] as Node3D
	return null


## 右货架三个技能道具的点击区域
func _item_at(point: Vector2) -> Node3D:
	if _item_rects.is_empty():
		_build_shelf_rects("ShelfRight", _item_rects)
	for entry: Dictionary in _item_rects:
		if (entry["rect"] as Rect2).has_point(point):
			return entry["node"] as Node3D
	return null


## 把货架上每个带 display_name 的模型投影成屏幕矩形，作为点击命中区
func _build_shelf_rects(shelf_name: String, out: Array) -> void:
	var shelf: Node3D = get_node_or_null("ShopPanel/Pages/PropShopPage/ShopViewport/PropShop/" + shelf_name)
	var cam: Camera3D = get_node_or_null("ShopPanel/Pages/PropShopPage/ShopViewport/PropShop/ShopCamera")
	if shelf == null or cam == null:
		return
	for item: Node3D in shelf.get_children():
		if not item.has_meta("display_name"):
			continue
		out.append({"rect": _screen_rect_of(item, cam).grow(6.0), "node": item})


## 左右货架商品共用同一张介绍卡：大标题 → 预览 → 定价 → 技能 → 介绍 → 购买
func _open_item_card(item: Node3D) -> void:
	_card_item = item
	_card_title.text = String(item.get_meta("display_name", "道具"))
	_card_price.text = "¥" + str(_meta_price(item))
	_card_skill.text = "技能：" + _meta_skill(item)
	_card_desc.text = String(item.get_meta("description", ""))
	_set_notice("", Color("#a9d98f")) # 每次换卡清空购买反馈，同时保持卡片高度不变
	_show_item_preview(String(item.get_meta("model_path", "")), _meta_id(item))
	_refresh_card_buy_state()
	if _block_reason(item) == "金币不足": # 买不起时先把原因写在卡内，按钮同步置灰
		_set_notice("金币不足，还差 ¥" + str(_meta_price(item) - _balance()), Color("#e7a6a4"))
	_card_layer.visible = true


func _close_item_card() -> void:
	if _card_layer != null:
		_card_layer.visible = false


func _on_card_layer_input(event: InputEvent) -> void:
	# 只有点在卡片外的遮罩上才关闭（卡片本体 mouse_filter = STOP，会自己吃掉点击）
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_item_card()


## 购买：依次判断已拥有 / 金币 / 背包位置，成功后按类型入包（锤子区 / 技能道具区）
func _on_card_buy_pressed() -> void:
	if _card_item == null or item_system == null:
		return
	var info := {
		"id": _meta_id(_card_item),
		"kind": _meta_kind(_card_item),
		"name": String(_card_item.get_meta("display_name", "道具")),
		"price": _meta_price(_card_item),
		"skill": _meta_skill(_card_item),
		"desc": String(_card_item.get_meta("description", "")),
		"model_path": String(_card_item.get_meta("model_path", "")),
	}
	var result: Dictionary = item_system.purchase(info)
	if not bool(result.get("ok", false)):
		_set_notice(String(result.get("reason", "无法购买")), Color("#e7a6a4"))
		_refresh_card_buy_state()
		return
	Sound.play("cash")
	_set_notice("已加入背包「" + String(info["name"]) + "」 -¥" + str(info["price"]) + "，余额 ¥" + str(_balance()), Color("#a9d98f"))
	_refresh_card_buy_state()


# 左货架沿用 hammer_* 键名，右货架用 item_* 键名，这里统一读取
func _meta_id(item: Node3D) -> String:
	return String(item.get_meta("item_id", item.get_meta("hammer_id", "")))


func _meta_price(item: Node3D) -> int:
	return int(item.get_meta("item_price", item.get_meta("hammer_price", 0)))


func _meta_skill(item: Node3D) -> String:
	return String(item.get_meta("item_skill", item.get_meta("hammer_skill", "")))


func _meta_kind(item: Node3D) -> String:
	if item.has_meta("item_kind"):
		return String(item.get_meta("item_kind"))
	return "hammer" if item.has_meta("hammer_id") else "item"


## 购买前的拦截原因（已拥有 / 背包已满 / 金币不足）；空字符串 = 可以购买
func _block_reason(item: Node3D) -> String:
	if item_system == null:
		return ""
	if _meta_kind(item) == "hammer" and item_system.has_hammer(_meta_id(item)):
		return "已拥有"
	if _balance() < _meta_price(item):
		return "金币不足"
	if not item_system.can_store(_meta_kind(item), _meta_id(item)):
		return "背包已满"
	return ""


func _refresh_card_buy_state() -> void:
	if _card_buy == null:
		return
	var reason := _block_reason(_card_item) if _card_item != null else ""
	_card_buy.text = "已拥有" if reason == "已拥有" else "购买"
	# 已拥有 / 金币不足：按钮置灰；背包已满保留可点，点了在卡内提示「背包已满」
	_card_buy.disabled = reason == "已拥有" or reason == "金币不足"


func _balance() -> int:
	if _host == null:
		return 0
	var value: Variant = _host.get("score")
	return int(value) if value != null else 0


func _set_notice(text: String, color: Color) -> void:
	_card_notice.text = text
	_card_notice.add_theme_color_override("font_color", color)


## 新局重置：已购锤子与消耗型道具清空（main.reset_game 调用，语义同 shop.reset_run）
func reset_purchases() -> void:
	if item_system != null:
		item_system.reset_run()
	if _bag_page != null and _bag_page.has_method("refresh"):
		_bag_page.refresh()
	if _card_layer != null and _card_layer.visible:
		_refresh_card_buy_state()


# ---- 介绍卡里的锤子外观（独立 SubViewport 实时渲染） ----

# ---- 介绍卡里的商品外观（独立 SubViewport 实时渲染） ----

func _show_item_preview(model_path: String, item_id: String) -> void:
	_ensure_preview_viewport()
	if is_instance_valid(_preview_model):
		_preview_model.free() # 立即释放，避免旧模型参与取景
		_preview_model = null
	var packed: Resource = load(model_path) if model_path != "" else null
	if packed is PackedScene:
		var model: Node = (packed as PackedScene).instantiate()
		if model is Node3D:
			_preview_model = model as Node3D
			_preview_pivot.add_child(_preview_model)
			if item_id == "golden":
				_tune_golden_preview(_preview_model)
		else:
			model.free()
	_frame_preview_camera()
	_card_preview.texture = _preview_vp.get_texture()


func _ensure_preview_viewport() -> void:
	if _preview_vp != null:
		return
	_preview_vp = SubViewport.new()
	_preview_vp.name = "ItemCardPreview"
	_preview_vp.size = HAMMER_PREVIEW_SIZE
	_preview_vp.transparent_bg = true
	_preview_vp.own_world_3d = true
	_preview_vp.handle_input_locally = false
	_preview_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_preview_vp)

	# 与图标烘焙同一套环境：透明底 + 环境光，保证暗铁 / 深木也有层次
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


## 按模型包围盒自动取景：正交相机 + 略偏右上的正面视角
func _frame_preview_camera() -> void:
	var box := AABB()
	var first := true
	if is_instance_valid(_preview_model):
		for vi in _preview_model.find_children("*", "VisualInstance3D", true, false):
			var inst := vi as VisualInstance3D
			var b: AABB = inst.global_transform * inst.get_aabb()
			box = b if first else box.merge(b)
			first = false
	if first:
		box = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	var center := box.get_center()
	var max_dim := maxf(maxf(box.size.x, box.size.y), box.size.z)
	_preview_cam.size = max_dim * 1.12
	var dir := Vector3(0.42, 0.26, 1.0).normalized()
	_preview_cam.position = center + dir * (max_dim * 3.0 + 1.0)
	_preview_cam.look_at(center, Vector3.UP)
	_preview_cam.near = 0.05
	_preview_cam.far = 64.0


## 黄金锤纯金属材质在无反射场景会发黑，压金属度 + 收粗糙度（与左货架一致）
func _tune_golden_preview(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var tuned: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				tuned.metallic = GOLDEN_PREVIEW_METALLIC
				tuned.roughness = GOLDEN_PREVIEW_ROUGHNESS
				mi.set_surface_override_material(i, tuned)
