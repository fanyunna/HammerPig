extends CanvasLayer
## 全屏商店总面板（ShopPanel）；入口已并入主场景顶栏「商店」（见 main.gd 的 SHOP_NAV_RECT）。
## 顶部标签固定顺序：存钱罐、道具商店，默认选中「存钱罐」，选中标签黄色高亮。
## 两个完全独立的页面，各自持有独立的 PropShop 实例（SubViewport + 独立 3D 世界）：
## 样式相同的货架 + 相同黑色背景；买猪单独一个界面——6 只猪只在存钱罐页，道具只在道具商店页。
## 关闭方式：顶栏「商店」再点一次、右下角「继续」按钮、Esc / T 键。
## 存钱罐页左侧 6 只猪可点击购买解锁：扣 main.score、写 unlocked_pig_ids，
## 解锁后加入猪群刷新；价格/提示用 balance.json 的 unlock_price，开局只有粉猪。

enum Tab { PIGGY_BANK, PROP_SHOP }

# ---- 存钱罐页货架：6 种新猪陈列，一只猪独占一个隔间（复用游戏里完整猪模型，自带原色贴图） ----
const Pig3DScript := preload("res://scripts/pig3d.gd")
# 货架左右各三层 = 共 6 个隔间，每层左右各放一只；id 取自 data/balance.json 的 pig_types
const PIG_SHELF_LAYOUT := [
	["piggy", "blue"],       # 顶层：左 / 右
	["winged", "wood"],      # 中层：左 / 右
	["blackgold", "redwing"],# 底层：左 / 右
]
# 左、右隔间的中心 x：射线实测竖板在 x=-2.26/-2.18（左侧外墙）和 -0.11/0.11（中柱），
# 左隔间内部 ≈ -2.18 ~ -0.11、右隔间内部 ≈ 0.11 ~ 2.18，中心各取 ±1.145。
const PIG_SHELF_X := [-1.145, 1.145]
# 三层隔板的真实板面 y：用射线-三角形求交在猪所在 (x,z) 实测 market_stall_clean 得出，
# 左右两侧货架完全对称（实测结果一致）。
# 注意不能用 shelf_right.gd 的道具标定值（0.30/-0.315）：道具模型原点在中心、底面偏移不同，
# 视觉上刚好贴合，但猪的 AABB 底面对不上，会整体悬空。道具层仍用原值，互不影响。
const PIG_SHELF_BOARD_Y := [0.25, -0.46, -1.22]
# 各隔间的上界（上方那块板的下表面）：射线实测同一条竖直线上 y=0.86 / 0.13 / -0.55。
# 买猪按钮命中区按这个范围裁剪，避免包围盒偏大的模型压到相邻隔间。
const PIG_CELL_TOP_Y := [0.86, 0.13, -0.55]
const PIG_SHELF_Z := 0.12 # 靠近板面前区
# 各猪模型包围盒高度不同（普通猪 1.93，翅膀猪 1.43），统一 scale 会让普通猪撞上层板面；
# 改为按包围盒高度归一化到统一视觉高度，底部精确贴板面。
# 一只猪独占一个隔间后可以放大些（隔间净高约 0.59）。
const PIG_SHELF_TARGET_HEIGHT := 0.50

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

# 提示卡片配色（与商店风格统一：深棕底 + 金边）
const COLOR_TIP_BG := Color(0.12, 0.09, 0.07, 0.97)
const COLOR_TIP_BORDER := Color(0.72, 0.55, 0.12)
const COLOR_TIP_TITLE := Color(0.96, 0.78, 0.25)

var _current_tab: Tab = Tab.PROP_SHOP
var _item_rects: Array = [] # [{rect: Rect2, item_name: String, desc: String}]
var _tooltip: PanelContainer
var _tip_title: Label
var _tip_desc: Label
# 价格标签数据：猪的解锁价取自 balance.json，道具价取自 shop.json（skill_price）
var _pig_prices: Dictionary = {}
var _pig_names: Dictionary = {} # id -> label，用于购买提示
var _prop_price: int = 180
# 买猪：main 是根节点（main.gd 无 class_name，动态访问 score / unlocked_pig_ids）
var _main: Node = null
var _pig_tag_labels: Dictionary = {} # id -> Label，解锁后把价格牌改成「已解锁」
var _toast: Label # 购买/失败提示（挂在商店面板顶层）
var _toast_timer: float = 0.0

var _tab_normal: StyleBoxFlat
var _tab_hover: StyleBoxFlat
var _tab_selected: StyleBoxFlat
var _btn_normal: StyleBoxFlat
var _btn_hover: StyleBoxFlat
var _btn_pressed: StyleBoxFlat

@onready var shop_panel: Control = $ShopPanel
@onready var tab_piggy_bank: Button = $ShopPanel/TabBar/TabPiggyBank
@onready var tab_prop_shop: Button = $ShopPanel/TabBar/TabPropShop
@onready var piggy_bank_page: Control = $ShopPanel/Pages/PiggyBankPage
@onready var prop_shop_page: Control = $ShopPanel/Pages/PropShopPage
@onready var continue_button: Button = $ShopPanel/ContinueButton


func _ready() -> void:
	# main.gd 是根节点（HammerPig），本脚本挂在它的子节点 ShopLayer 上
	_main = get_parent()
	_build_styles()
	_apply_round_button_styles()
	_build_toast()

	continue_button.pressed.connect(close_panel)
	tab_piggy_bank.pressed.connect(_select_tab.bind(Tab.PIGGY_BANK))
	tab_prop_shop.pressed.connect(_select_tab.bind(Tab.PROP_SHOP))

	# 页面分工（买猪单独一个界面）：
	# - 存钱罐页：只放 6 种新猪陈列（可点击购买），原来的三个旧存钱罐模型和右货架都撤掉；
	# - 道具商店页：只留右侧技能道具（ShelfRight），左货架空着。
	var piggy_shelf_left: Node3D = get_node_or_null(
		"ShopPanel/Pages/PiggyBankPage/ShopViewportPiggy/PropShopPiggy/ShelfLeft")
	if piggy_shelf_left:
		piggy_shelf_left.queue_free()
	var piggy_shelf_right: Node3D = get_node_or_null(
		"ShopPanel/Pages/PiggyBankPage/ShopViewportPiggy/PropShopPiggy/ShelfRight")
	if piggy_shelf_right:
		piggy_shelf_right.queue_free()
	var props_shelf_left: Node3D = get_node_or_null(
		"ShopPanel/Pages/PropShopPage/ShopViewport/PropShop/ShelfLeft")
	if props_shelf_left:
		props_shelf_left.queue_free()
	_build_pig_shelf()

	_select_tab(Tab.PIGGY_BANK) # 默认选中「存钱罐」：打开商店就能看到可买的猪
	_build_tooltip()
	call_deferred("_build_price_tags") # 等子场景都就绪后再按投影定位价格牌


## 存钱罐页左半货架：把 6 种新猪按三层×两只摆上去，复用游戏内的完整猪模型（自带原色贴图）。
func _build_pig_shelf() -> void:
	var prop_shop: Node3D = get_node_or_null(
		"ShopPanel/Pages/PiggyBankPage/ShopViewportPiggy/PropShopPiggy")
	if prop_shop == null:
		return
	# 读 balance.json 的 pig_types，按 id 取每种猪的配置
	var types_by_id: Dictionary = {}
	var file := FileAccess.open("res://data/balance.json", FileAccess.READ)
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if parsed is Dictionary:
			for entry in parsed.get("pig_types", []):
				if entry is Dictionary:
					types_by_id[String(entry.get("id", ""))] = entry
	if types_by_id.is_empty():
		push_warning("商店猪货架：读不到 pig_types，跳过陈列")
		return
	var shelf := Node3D.new()
	shelf.name = "PigDisplayShelf"
	prop_shop.add_child(shelf)
	for row in range(PIG_SHELF_LAYOUT.size()):
		var ids: Array = PIG_SHELF_LAYOUT[row]
		var board_y: float = float(PIG_SHELF_BOARD_Y[row])
		for col in range(ids.size()):
			var id := String(ids[col])
			var pig_type: Dictionary = types_by_id.get(id, {})
			if pig_type.is_empty():
				continue
			var pig: Node3D = Pig3DScript.make_display_model(pig_type)
			pig.name = "DisplayPig_" + id
			shelf.add_child(pig)
			# 按各自可见包围盒归一化：高度固定，scale 和贴板 y 都从实测 AABB 算
			var aabb := _visible_aabb(pig)
			var size_y: float = aabb.size.y if aabb.size.y > 0.0 else 1.926
			var s: float = PIG_SHELF_TARGET_HEIGHT / size_y
			pig.scale = Vector3.ONE * s
			pig.position = Vector3(
				float(PIG_SHELF_X[col]),
				board_y - aabb.position.y * s, # 让包围盒底面正好落在板面顶部
				PIG_SHELF_Z)


## 合并节点下所有「可见」MeshInstance3D 的包围盒（pig 根节点局部坐标）。
## 必须先 add_child 到树里再调用——global_transform 在未入树时不可靠。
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
		# 用相对 node 的变换，避免依赖 global_transform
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


func _load_shop_prices() -> void:
	var f := FileAccess.open("res://data/balance.json", FileAccess.READ)
	if f != null:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary:
			for entry in parsed.get("pig_types", []):
				if entry is Dictionary:
					var pid := String(entry.get("id", ""))
					_pig_prices[pid] = int(entry.get("unlock_price", 0))
					_pig_names[pid] = String(entry.get("label", pid))
	var s := FileAccess.open("res://data/shop.json", FileAccess.READ)
	if s != null:
		var parsed2: Variant = JSON.parse_string(s.get_as_text())
		s.close()
		if parsed2 is Dictionary:
			_prop_price = int(parsed2.get("skill_price", 180))


# 隔板前沿横板：价格牌中心贴在这条竖直木板上。y=板面顶-板厚一半，z=前沿。
const TAG_BOARD_Z := 0.5 # 隔板前沿 z（探测：该 z 下三层横板面投影与截图吻合）
const TAG_BOARD_Y_DROP := 0.06 # 板面顶往下约半块板厚 = 横板竖直面中心
const TAG_BOARD_Y := [0.25, -0.46, -1.22] # 三层板面顶（与 PIG_SHELF_BOARD_Y 一致）

## 按原作样式：每件商品所在层的隔板前沿横板上贴一块深色小牌，浅色字标购买价。
## 道具价牌挂道具页、猪价牌挂存钱罐页（各自随页面显示/隐藏）。
func _build_price_tags() -> void:
	_load_shop_prices()
	# ---- 道具商店页：右侧 3 个技能道具，统一用 shop.json 的 skill_price ----
	# 统一放在顶层横板（道具占上两层，标签集中贴顶层更整齐）。
	var prop_cam: Camera3D = get_node_or_null(
		"ShopPanel/Pages/PropShopPage/ShopViewport/PropShop/ShopCamera")
	var shelf_right: Node3D = get_node_or_null(
		"ShopPanel/Pages/PropShopPage/ShopViewport/PropShop/ShelfRight")
	if prop_cam != null and shelf_right != null:
		for item: Node3D in shelf_right.get_children():
			if not item.has_meta("display_name"):
				continue
			var by: float = float(TAG_BOARD_Y[0])
			if item.global_position.y < 0.0: # 第二层的印章
				by = float(TAG_BOARD_Y[1])
			var sp := prop_cam.unproject_position(Vector3(
				item.global_position.x, by - TAG_BOARD_Y_DROP, TAG_BOARD_Z))
			_add_price_tag(sp, "¥" + str(_prop_price), prop_shop_page)
	# ---- 存钱罐页：左侧 6 只猪，各自 balance.json 的 unlock_price，0 表示默认拥有 ----
	var pig_cam: Camera3D = get_node_or_null(
		"ShopPanel/Pages/PiggyBankPage/ShopViewportPiggy/PropShopPiggy/ShopCamera")
	var pig_shelf: Node3D = get_node_or_null(
		"ShopPanel/Pages/PiggyBankPage/ShopViewportPiggy/PropShopPiggy/PigDisplayShelf")
	if pig_cam != null and pig_shelf != null:
		for row in range(PIG_SHELF_LAYOUT.size()):
			for id in PIG_SHELF_LAYOUT[row]:
				var pig: Node3D = pig_shelf.get_node_or_null("DisplayPig_" + String(id))
				if pig == null:
					continue
				var price: int = int(_pig_prices.get(String(id), 0))
				var text := _pig_tag_text(String(id), price)
				var by: float = float(TAG_BOARD_Y[row])
				var sp := pig_cam.unproject_position(Vector3(
					pig.global_position.x, by - TAG_BOARD_Y_DROP, TAG_BOARD_Z))
				_pig_tag_labels[String(id)] = _add_price_tag(sp, text, piggy_bank_page)
				_add_pig_button(pig, pig_cam, String(id), row)


func _add_price_tag(center: Vector2, text: String, page: Control) -> Label:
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
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.88, 0.84, 0.74))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_child(label)
	page.add_child(tag)
	tag.reset_size()
	tag.position = Vector2(center.x - tag.size.x * 0.5,
		center.y - tag.size.y * 0.5)
	return label


## 价格牌文字：默认拥有 / 已解锁 / 待解锁价格，取决于解锁状态与 unlock_price。
func _pig_tag_text(id: String, price: int) -> String:
	if _main != null and _main.unlocked_pig_ids.has(id):
		return "已解锁"
	return "已拥有" if price <= 0 else "¥" + str(price)


# ---- 买猪：点击猪 → 扣钱 → 写解锁列表 → 刷新价格牌 ----

## 构建购买反馈提示（挂在商店面板顶层，淡入淡出由 _process 驱动）
func _build_toast() -> void:
	_toast = Label.new()
	_toast.name = "BuyToast"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_color_override("font_color", Color("#ffe9a8"))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.set_anchor(SIDE_LEFT, 0.5)
	_toast.set_anchor(SIDE_RIGHT, 0.5)
	_toast.offset_left = -320
	_toast.offset_right = 320
	_toast.offset_top = 168
	_toast.offset_bottom = 214
	_toast.visible = false
	shop_panel.add_child(_toast) # 最后加入 → 绘制在最上层


func _show_toast(text: String) -> void:
	if _toast == null:
		return
	_toast.text = text
	_toast.visible = true
	_toast_timer = 2.4


## 给一只陈列猪盖透明按钮作点击命中区：用模型屏幕投影矩形，和价格牌同一相机。
## 命中区再按所属隔间的上下范围裁剪——翅膀猪这类包围盒偏大的模型，AABB 投影会压到
## 相邻隔间，不裁剪的话点下层猪可能命中上层按钮。
func _add_pig_button(pig: Node3D, cam: Camera3D, id: String, row: int) -> void:
	var rect: Rect2 = _screen_rect_of(pig, cam).grow(4.0)
	var px: float = pig.global_position.x
	var cell_top := cam.unproject_position(Vector3(px, float(PIG_CELL_TOP_Y[row]), PIG_SHELF_Z)).y
	var cell_bottom := cam.unproject_position(Vector3(px, float(PIG_SHELF_BOARD_Y[row]), PIG_SHELF_Z)).y
	rect.position.y = maxf(rect.position.y, cell_top)
	rect.size.y = minf(rect.end.y, cell_bottom) - rect.position.y
	if rect.size.x < 8.0 or rect.size.y < 8.0:
		return
	var btn := Button.new()
	btn.name = "BuyPig_" + id
	btn.flat = true
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	btn.position = rect.position
	btn.size = rect.size
	btn.pressed.connect(buy_pig.bind(id))
	piggy_bank_page.add_child(btn) # 盖在价格牌之后 → 点击优先命中按钮
	# 鼠标进入时给出可购买提示
	var tip := String(_pig_names.get(id, id))
	var price: int = int(_pig_prices.get(id, 0))
	btn.tooltip_text = ("解锁「" + tip + "」¥" + str(price)) if price > 0 else ("「" + tip + "」默认拥有")


## 点击某只猪：已拥有则提示；钱不够提示差额；否则扣钱并解锁。
func buy_pig(id: String) -> void:
	if _main == null:
		return
	var price: int = int(_pig_prices.get(id, 0))
	var name := String(_pig_names.get(id, id))
	if _main.unlocked_pig_ids.has(id):
		_show_toast("「" + name + "」已解锁，会在猪群刷新时出现")
		return
	if price <= 0:
		_show_toast("「" + name + "」默认拥有")
		return
	if int(_main.score) < price:
		_show_toast("解锁「" + name + "」需要 ¥" + str(price) + " · 当前 ¥" + str(int(_main.score)))
		return
	_main.score -= price
	_main.unlocked_pig_ids.append(id)
	Sound.play("cash")
	_main.queue_redraw() # 顶栏金币数字即时刷新
	var lbl: Label = _pig_tag_labels.get(id)
	if lbl != null:
		lbl.text = "已解锁"
	# 买完弹「XX 已解锁！」庆祝画面（原作那套）；拿不到面板就退回文字提示
	if _toast != null:
		_toast.visible = false
		_toast_timer = 0.0
	var unlock_layer := _main.get_node_or_null("PigUnlockLayer")
	if unlock_layer != null and unlock_layer.has_method("open_for"):
		unlock_layer.call("open_for", id)
	else:
		_show_toast("已解锁「" + name + "」！之后会加入猪群")


func _process(_delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= _delta
		if _toast_timer <= 0.0 and _toast != null:
			_toast.visible = false

	if _tooltip == null:
		return
	if not shop_panel.visible or not prop_shop_page.visible:
		_tooltip.visible = false
		return
	if _item_rects.is_empty():
		_build_item_rects()
	var mouse := shop_panel.get_local_mouse_position()
	var hit: Dictionary = {}
	for entry: Dictionary in _item_rects:
		if (entry["rect"] as Rect2).has_point(mouse):
			hit = entry
			break
	if hit.is_empty():
		_tooltip.visible = false
		return
	_show_tooltip(hit)


func _unhandled_input(event: InputEvent) -> void:
	if not shop_panel.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_T:
			close_panel()
			get_viewport().set_input_as_handled()


func toggle_panel() -> void:
	if shop_panel.visible:
		close_panel()
	else:
		open_panel()


func open_panel() -> void:
	shop_panel.visible = true
	_refresh_pig_tags() # 可能在旧商店解锁过，打开时同步价格牌
	_sync_main_cursor()


func _refresh_pig_tags() -> void:
	if _main == null:
		return
	for id in _pig_tag_labels.keys():
		var lbl: Label = _pig_tag_labels[id]
		if lbl != null and is_instance_valid(lbl):
			lbl.text = _pig_tag_text(String(id), int(_pig_prices.get(String(id), 0)))


func close_panel() -> void:
	shop_panel.visible = false
	_sync_main_cursor()


## 面板开着时主场景要把系统箭头还回来（锤子被这层盖住，藏箭头等于没指针）。
func is_panel_open() -> bool:
	return shop_panel != null and shop_panel.visible


func _sync_main_cursor() -> void:
	if _main != null and _main.has_method("sync_cursor"):
		_main.call("sync_cursor")


func _select_tab(tab: Tab) -> void:
	_current_tab = tab
	# 两个完全独立的页面：各自的 SubViewport 各自显示/隐藏。
	piggy_bank_page.visible = tab == Tab.PIGGY_BANK
	prop_shop_page.visible = tab == Tab.PROP_SHOP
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
	# 悬浮图标已撤，只剩面板右下角「继续」按钮保留文字边距
	_apply_button_styles(continue_button, 20.0, 8.0, 12)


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


# ---- 道具悬浮提示卡片 ----

func _build_tooltip() -> void:
	_tooltip = PanelContainer.new()
	_tooltip.name = "ItemTooltip"
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE # 不挡住悬停检测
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
	_tip_title.add_theme_color_override("font_color", COLOR_TIP_TITLE)
	_tip_desc = Label.new()
	_tip_desc.add_theme_font_size_override("font_size", 16)
	_tip_desc.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
	_tip_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_desc.custom_minimum_size = Vector2(300, 0)
	vbox.add_child(_tip_title)
	vbox.add_child(_tip_desc)
	_tooltip.add_child(vbox)
	_tooltip.visible = false
	shop_panel.add_child(_tooltip) # 最后加入 → 绘制在最上层


func _build_item_rects() -> void:
	var shelf: Node3D = get_node_or_null("ShopPanel/Pages/PropShopPage/ShopViewport/PropShop/ShelfRight")
	var cam: Camera3D = get_node_or_null("ShopPanel/Pages/PropShopPage/ShopViewport/PropShop/ShopCamera")
	if shelf == null or cam == null:
		return
	for item: Node3D in shelf.get_children():
		if not item.has_meta("display_name"):
			continue
		_item_rects.append({
			"rect": _screen_rect_of(item, cam).grow(6.0),
			"item_name": item.get_meta("display_name"),
			"desc": item.get_meta("description"),
		})


# 把道具的世界包围盒 8 个角反投影到屏幕，取外接矩形作为悬停区域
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


func _show_tooltip(entry: Dictionary) -> void:
	if _tip_title.text != entry["item_name"]:
		_tip_title.text = entry["item_name"]
		_tip_desc.text = entry["desc"]
		_tooltip.reset_size()
	var pos: Vector2 = shop_panel.get_local_mouse_position() + Vector2(18, 18)
	pos.x = clampf(pos.x, 8.0, shop_panel.size.x - _tooltip.size.x - 8.0)
	pos.y = clampf(pos.y, 8.0, shop_panel.size.y - _tooltip.size.y - 8.0)
	_tooltip.position = pos
	_tooltip.visible = true
