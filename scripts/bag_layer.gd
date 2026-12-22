extends CanvasLayer
## 独立背包层（BagLayer）：从商店面板拆出来的「我的背包」。
## 面板 BagPanel 挂 bag_page.gd（锤子 3 格 + 技能道具 6 格 + 详情 + 使用/装备）。
## 入口：顶栏「背包 [I]」按钮 / I 键；关闭：右上角 ✕、Esc / I 键。
## 装备锤子或使用道具后由 bag_page 的 close_requested 自动收起。

const COLOR_BUTTON_BG := Color(0.16, 0.12, 0.09, 0.94)
const COLOR_BUTTON_HOVER := Color(0.26, 0.2, 0.14, 0.96)
const COLOR_BUTTON_PRESSED := Color(0.1, 0.08, 0.06, 0.96)
const COLOR_BORDER := Color(0.55, 0.42, 0.25)
const COLOR_TEXT_LIGHT := Color(0.92, 0.88, 0.82)
const COLOR_UI_GOLD := Color("#c79a5e") # 与鼠标光标同色：常态金色，悬停/按下变白

var _main: Node = null
var item_system = null # 全局道具管理器（ItemSystem 节点）

@onready var bag_panel: Control = $BagPanel
@onready var close_button: Button = $BagPanel/CloseButton


func _ready() -> void:
	_main = get_parent() # main.gd 是根节点
	item_system = _main.get_node_or_null("ItemSystem")
	_style_close_button()
	close_button.pressed.connect(close_panel)
	if bag_panel.has_method("bind_item_system"):
		bag_panel.bind_item_system(item_system)
	if bag_panel.has_signal("close_requested") and not bag_panel.close_requested.is_connected(close_panel):
		bag_panel.close_requested.connect(close_panel)
	bag_panel.visible = false


func toggle_panel() -> void:
	if bag_panel.visible:
		close_panel()
	else:
		open_panel()


func open_panel() -> void:
	bag_panel.visible = true
	Sound.play("page", 1.25, 0.6) # 背包摊开
	if bag_panel.has_method("refresh"):
		bag_panel.refresh() # 按最新库存重填格子
	_sync_main_cursor()


func close_panel() -> void:
	var was_open: bool = bag_panel.visible
	bag_panel.visible = false
	if was_open:
		Sound.play("click")
	_sync_main_cursor()


## 背包是否盖在游戏上：main.sync_cursor / 模态判断用
func is_panel_open() -> bool:
	return bag_panel != null and bag_panel.visible


func _unhandled_input(event: InputEvent) -> void:
	if bag_panel == null or not bag_panel.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_I:
			close_panel()
			get_viewport().set_input_as_handled()


func _sync_main_cursor() -> void:
	if _main != null and _main.has_method("sync_cursor"):
		_main.call("sync_cursor")


func _style_close_button() -> void:
	var states := {
		"normal": COLOR_BUTTON_BG,
		"hover": COLOR_BUTTON_HOVER,
		"pressed": COLOR_BUTTON_PRESSED,
	}
	for state: String in states.keys():
		var sb := StyleBoxFlat.new()
		sb.bg_color = states[state]
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(2)
		sb.border_color = COLOR_BORDER
		sb.content_margin_left = 4.0
		sb.content_margin_right = 4.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		close_button.add_theme_stylebox_override(state, sb)
	close_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	close_button.add_theme_color_override("font_color", COLOR_UI_GOLD)
	close_button.add_theme_color_override("font_hover_color", Color.WHITE)
	close_button.add_theme_color_override("font_pressed_color", Color.WHITE)
