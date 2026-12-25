extends Control
## 道具全局管理器（ItemSystem）：商店购买入包、背包库存、消耗型道具效果与限时计时。
## 作为 main 场景的常驻子节点存在，不依赖商店 / 背包界面：关闭背包不会清掉已购道具，
## 也不会中断已经开始的限时效果（30 秒计时只在这里走）。
##
## 库存约定：
## - 锤子固定 3 格，按 catalog 顺序各占一格，每把最多一个；
## - 技能道具 6 格，同类道具叠加计数，数量归零后格子清空；
## - 锤子与技能道具分开存放，互不混格。

signal inventory_changed # 库存变化：背包页据此刷新格子

const HAMMER_SLOTS := 3
const SKILL_SLOTS := 6
const DRINK_STAMINA := 20.0 # 能量饮料：立即恢复体力
const STAMP_DAYS := 2 # 延期印章：截止日期延后天数
const STAMP_WINDOW := 2 # 临期判定：剩余天数 <= 2
const STAMP_PREPARE_SECONDS := 3.0 # 使用延期印章后先走 3 秒倒计时，期间主页面保持暂停
const SLOW_SECONDS := 30.0 # 时光沙漏：减速持续秒数
const SLOW_MULT := 0.45 # 减速期间小猪速度倍率
const PREPARE_SECONDS := 3.0 # 使用沙漏后中央 3、2、1 准备倒计时

## 锤子固定槽位顺序：与商品目录对应，买到的锤子各占自己那一格
const HAMMER_SLOT_IDS := ["toy", "shock", "golden"]
## 装备后替换游戏主页「手 + 锤」敲击模型的资产（与 hammer_grip.glb 同一套朝向约定）
const HAMMER_HAND_PATHS := {
	"toy": "res://models/hammer_action/toy hand.glb",
	"shock": "res://models/hammer_action/shock hand.glb",
	"golden": "res://models/hammer_action/golden hand.glb",
}

## 绘制布局
const EFFECT_CHIP := Rect2(18, 82, 250, 44)
const STAMP_PANEL := Rect2(340, 150, 600, 500)
const STAMP_ROW_TOP := 238.0
const STAMP_ROW_H := 46.0
const STAMP_ROW_GAP := 8.0
const STAMP_ROW_MAX := 6
const STAMP_CANCEL := Rect2(540, 582, 200, 46)
## 选中账单后的二次确认框：只有点「确认」才真正延期并扣印章
const STAMP_CONFIRM := Rect2(390, 292, 500, 216)
const STAMP_CONFIRM_OK := Rect2(520, 442, 120, 42)
const STAMP_CONFIRM_CANCEL := Rect2(660, 442, 120, 42)
const TOAST_RECT := Rect2(400, 690, 480, 46)

const COLOR_GOLD := Color(0.96, 0.78, 0.25)
const COLOR_TEXT := Color(0.94, 0.89, 0.8)
const COLOR_DIM := Color(0.82, 0.75, 0.63)
const COLOR_BAD := Color(0.91, 0.65, 0.64)

var host: Node = null

# ---- 库存 ----
var hammers: Array = [{}, {}, {}] # 固定 3 格：空 {} / 商品信息字典
var skill_items: Array = [{}, {}, {}, {}, {}, {}] # 固定 6 格，同类叠加
var equipped_hammer := "" # 当前装备的锤子 id；空 = 默认铁锤

# ---- 限时效果与临时界面 ----
var slow_time := 0.0 # 减速剩余秒数
var prepare_time := 0.0 # 3、2、1 准备倒计时剩余秒数
var stamp_prepare_time := 0.0 # 延期印章的 3 秒倒计时：结束前主页面保持暂停，结束后才打开选账单
var stamp_mode := false # 延期印章选账单模式（模态）
var _stamp_rows: Array = [] # [{bill: Dictionary, rect: Rect2, stampable: bool}]
var _stamp_confirm_bill: Dictionary = {} # 已选中、等待确认延期的账单；空 = 还在选账单
var _toast_text := ""
var _toast_time := 0.0


func _ready() -> void:
	host = get_parent()
	position = Vector2.ZERO
	size = Vector2(1280, 800) # 全屏覆盖层：选账单时靠它接住点击
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	reset_run()


## 新局：清空已购道具、已装备状态与限时效果
func reset_run() -> void:
	for i in range(hammers.size()):
		hammers[i] = {}
	for i in range(skill_items.size()):
		skill_items[i] = {}
	equipped_hammer = ""
	slow_time = 0.0
	prepare_time = 0.0
	stamp_prepare_time = 0.0
	_toast_text = ""
	_toast_time = 0.0
	_close_stamp_mode()
	_apply_hand_model("") # 新局恢复默认握锤模型
	inventory_changed.emit()
	queue_redraw()


# ---------- 查询 ----------

func has_hammer(id: String) -> bool:
	var slot := _hammer_slot(id)
	return slot >= 0 and not (hammers[slot] as Dictionary).is_empty()


func find_skill_item(id: String) -> Dictionary:
	for entry in skill_items:
		var info: Dictionary = entry
		if not info.is_empty() and String(info.get("id", "")) == id:
			return info
	return {}


## 技能道具还能不能进包：已有同种可叠，否则要有空格
func has_free_skill_slot_for(id: String) -> bool:
	if not find_skill_item(id).is_empty():
		return true
	return _first_empty_skill_slot() >= 0


func item_count(id: String) -> int:
	var entry := find_skill_item(id)
	return int(entry.get("count", 0)) if not entry.is_empty() else 0


func skill_slot_count() -> int:
	var used := 0
	for entry in skill_items:
		if not (entry as Dictionary).is_empty():
			used += 1
	return used


func can_store(kind: String, id: String) -> bool:
	if kind == "hammer":
		return not has_hammer(id)
	return has_free_skill_slot_for(id)


# ---------- 购买 ----------

## 商店介绍卡调用：判断已拥有 / 金币 / 存放位置，成功时扣款并入包。
## info 需要 id / kind("hammer"|"item") / name / price / skill / desc / model_path
func purchase(info: Dictionary) -> Dictionary:
	var id := String(info.get("id", ""))
	var kind := String(info.get("kind", "item"))
	var price := int(info.get("price", 0))
	if id.is_empty():
		return _fail("道具信息缺失")
	if kind == "hammer" and has_hammer(id):
		return _fail("已拥有")
	var balance := _balance()
	if balance < price:
		return _fail("金币不足")
	if not can_store(kind, id):
		return _fail("背包已满")
	host.set("score", balance - price)
	if kind == "hammer":
		var hammer_slot := _hammer_slot(id)
		if hammer_slot < 0:
			host.set("score", balance) # 槽位异常：原路退回，别让钱白扣
			return _fail("背包已满")
		hammers[hammer_slot] = info.duplicate(true)
	else:
		var entry := find_skill_item(id)
		if entry.is_empty():
			var slot := _first_empty_skill_slot()
			if slot < 0:
				return _fail("背包已满")
			var stored: Dictionary = info.duplicate(true)
			stored["count"] = 1
			skill_items[slot] = stored
		else:
			entry["count"] = int(entry.get("count", 1)) + 1
	inventory_changed.emit()
	queue_redraw()
	return {"ok": true, "reason": ""}


# ---------- 装备 / 使用 ----------

func equip_hammer(id: String) -> bool:
	if not has_hammer(id):
		return false
	equipped_hammer = id
	# 当前手持锤子切换：玩法数值统一走旧 shop 模块的 current_hammer()
	var shop_mod: Variant = host.get("shop")
	if shop_mod != null:
		shop_mod.set("current_hammer_id", id)
	_apply_hand_model(id) # 游戏主页敲击的手 + 锤模型同步换成对应锤子
	inventory_changed.emit()
	return true


## 把当前装备的锤子同步到 3D 光标模型（main 延迟创建 hammer3d 时也会调用）
func apply_equipped_hand() -> void:
	_apply_hand_model(equipped_hammer)


func _apply_hand_model(id: String) -> void:
	if host == null:
		return
	var hand_path := String(HAMMER_HAND_PATHS.get(id, ""))
	var hammer_3d: Variant = host.get("hammer3d")
	if hammer_3d != null and hammer_3d.has_method("set_hand_model"):
		hammer_3d.call("set_hand_model", hand_path)
	# 3D 木桌模式实际显示的是 main.desk_grip（hammer3d 只是非桌面/备用光标），必须同步切换
	if host.has_method("set_hammer_hand_model"):
		host.call("set_hammer_hand_model", hand_path)


## 使用技能道具。成功返回 {ok:true}；失败返回 {ok:false, reason:"..."}。
## 使用成功后由背包页关闭面板，效果本身留在本管理器里继续计时。
func use_item(id: String) -> Dictionary:
	var entry := find_skill_item(id)
	if entry.is_empty() or int(entry.get("count", 0)) <= 0:
		return _fail("背包里没有这个道具")
	match id:
		"energy_drink":
			var settings_dict: Dictionary = host.get("settings")
			var max_stamina := float(settings_dict.get("stamina_max", 100))
			host.set("stamina", minf(max_stamina, float(host.get("stamina")) + DRINK_STAMINA))
			Sound.play("cash")
			_consume(id)
			_toast("能量饮料：体力 +" + str(int(DRINK_STAMINA)))
		"rubber_stamp":
			if _expiring_bills().is_empty():
				return _fail("当前没有可延期的账单")
			if stamp_prepare_time > 0.0:
				return _fail("延期印章使用中")
			# 先走 3 秒倒计时（主页面保持暂停），倒计时结束才弹出选账单
			stamp_prepare_time = STAMP_PREPARE_SECONDS
			Sound.play("click")
			queue_redraw()
			return {"ok": true, "reason": ""}
		"hourglass":
			if slow_time > 0.0 or prepare_time > 0.0:
				return _fail("效果正在生效")
			prepare_time = PREPARE_SECONDS
			slow_time = 0.0
			Sound.play("flip")
			_consume(id)
		_:
			return _fail("这个道具暂时无法使用")
	return {"ok": true, "reason": ""}


func _consume(id: String) -> void:
	var entry := find_skill_item(id)
	if entry.is_empty():
		return
	entry["count"] = int(entry.get("count", 1)) - 1
	if int(entry["count"]) <= 0:
		for i in range(skill_items.size()):
			var slot: Dictionary = skill_items[i]
			if not slot.is_empty() and String(slot.get("id", "")) == id:
				skill_items[i] = {}
				break
	inventory_changed.emit()
	queue_redraw()


# ---------- 每帧：全局限时效果 ----------

func _process(delta: float) -> void:
	if host == null:
		host = get_parent()
	if _toast_time > 0.0:
		_toast_time = maxf(0.0, _toast_time - delta)
	# 延期印章倒计时：本身就是暂停态，不受 _game_running 影响，走完才进选账单
	if stamp_prepare_time > 0.0:
		stamp_prepare_time = maxf(0.0, stamp_prepare_time - delta)
		if stamp_prepare_time <= 0.0:
			_open_stamp_mode()
	if _game_running():
		if prepare_time > 0.0:
			prepare_time = maxf(0.0, prepare_time - delta)
			if prepare_time <= 0.0:
				slow_time = SLOW_SECONDS # 准备结束：30 秒减速正式开始
				_toast("时光沙漏：小猪减速 " + str(int(SLOW_SECONDS)) + " 秒")
		elif slow_time > 0.0:
			slow_time = maxf(0.0, slow_time - delta)
			if slow_time <= 0.0:
				_toast("时光沙漏效果已结束") # 时间到自动移除效果
	if slow_time > 0.0 or prepare_time > 0.0 or stamp_mode or stamp_prepare_time > 0.0 or _toast_time > 0.0:
		queue_redraw()


## 限时效果只按游戏真正在跑的时间走：账单 / 商店等模态界面本来就暂停整局
func _game_running() -> bool:
	if host == null:
		return false
	if String(host.get("phase")) != "playing":
		return false
	if bool(host.get("intro_open")) or bool(host.get("bill_open")) or bool(host.get("bill_notice_open")):
		return false
	if int(host.get("bill_detail")) >= 0 or bool(host.get("help_open")) or bool(host.get("shop_open")):
		return false
	var build_mod: Variant = host.get("build")
	if build_mod != null and bool(build_mod.get("panel_open")):
		return false
	var shop_mod: Variant = host.get("shop")
	if shop_mod != null and bool(shop_mod.call("is_open")):
		return false
	var day_mod: Variant = host.get("day_events")
	if day_mod != null and bool(day_mod.call("is_open")):
		return false
	return true


## 小猪移速倍率：main 在每帧移动小猪时乘进来
func speed_mul() -> float:
	return SLOW_MULT if slow_time > 0.0 else 1.0


func is_modal() -> bool:
	# 倒计时阶段也要算模态：main 据此提前 return，体力与小猪都停住
	return stamp_mode or stamp_prepare_time > 0.0


# ---------- 延期印章：临期账单选择 ----------

func _open_stamp_mode() -> void:
	stamp_mode = true
	_stamp_confirm_bill = {}
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rebuild_stamp_rows()
	Sound.play("click")
	queue_redraw()


func _close_stamp_mode() -> void:
	stamp_mode = false
	_stamp_confirm_bill = {}
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_rows.clear()
	if is_inside_tree():
		queue_redraw()


## 一张账单能不能延期：已逾期的不行；剩余天数超过 STAMP_WINDOW 的也不行（离到期还远，不需要盖章）。
func _can_stamp(bill: Dictionary) -> bool:
	if host == null or bool(bill.get("overdue", false)):
		return false
	var days_left := int(bill.get("due_day", int(host.get("game_day")))) - int(host.get("game_day"))
	return days_left >= 0 and days_left <= STAMP_WINDOW


func _expiring_bills() -> Array:
	var out: Array = []
	if host == null:
		return out
	for raw_bill in host.get("bills"):
		var bill: Dictionary = raw_bill
		if _can_stamp(bill):
			out.append(bill)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("due_day", 0)) < int(b.get("due_day", 0)))
	return out


## 选账单列表：所有账单都列出来（不可延期的置灰），可延期的排在前面，最多显示 STAMP_ROW_MAX 行。
func _rebuild_stamp_rows() -> void:
	_stamp_rows.clear()
	if host == null:
		return
	var entries: Array = []
	for raw_bill in host.get("bills"):
		var bill: Dictionary = raw_bill
		entries.append({"bill": bill, "stampable": _can_stamp(bill)})
	entries.sort_custom(func(a, b):
		if bool(a.stampable) != bool(b.stampable):
			return bool(a.stampable)
		return int(a.bill.get("due_day", 0)) < int(b.bill.get("due_day", 0)))
	for i in range(mini(entries.size(), STAMP_ROW_MAX)):
		var rect := Rect2(
			STAMP_PANEL.position.x + 34.0,
			STAMP_ROW_TOP + float(i) * (STAMP_ROW_H + STAMP_ROW_GAP),
			STAMP_PANEL.size.x - 68.0,
			STAMP_ROW_H)
		_stamp_rows.append({
			"bill": entries[i]["bill"],
			"rect": rect,
			"stampable": bool(entries[i]["stampable"]),
		})


func _apply_stamp(bill: Dictionary) -> void:
	if find_skill_item("rubber_stamp").is_empty():
		Sound.play("click", 0.9, 0.5)
		_close_stamp_mode()
		return
	bill["due_day"] = int(bill.get("due_day", int(host.get("game_day")))) + STAMP_DAYS
	bill["due"] = String(host.call("format_game_date", int(bill["due_day"])))
	bill["overdue"] = false
	Sound.play("stamp")
	_consume("rubber_stamp")
	_close_stamp_mode()
	_toast("「" + String(bill.get("name", "账单")) + "」截止日期延后 " + str(STAMP_DAYS) + " 天")


func _gui_input(event: InputEvent) -> void:
	if not stamp_mode or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	# 确认框优先：确认才真延期并扣印章，取消只退回选账单
	if not _stamp_confirm_bill.is_empty():
		if STAMP_CONFIRM_OK.has_point(mb.position):
			var bill: Dictionary = _stamp_confirm_bill
			_stamp_confirm_bill = {}
			Sound.play("click")
			_apply_stamp(bill)
			accept_event()
			return
		if STAMP_CONFIRM_CANCEL.has_point(mb.position):
			_stamp_confirm_bill = {}
			Sound.play("click")
			queue_redraw()
			accept_event()
			return
		Sound.play("click", 0.85, 0.3) # 点在确认框外：轻响，不关闭
		return
	if STAMP_CANCEL.has_point(mb.position):
		Sound.play("click") # 取消延期
		_close_stamp_mode()
		accept_event()
		return
	for row: Dictionary in _stamp_rows:
		if (row["rect"] as Rect2).has_point(mb.position):
			if bool(row.get("stampable", false)):
				_stamp_confirm_bill = row["bill"] as Dictionary
				Sound.play("click")
				queue_redraw()
			else:
				Sound.play("deny") # 置灰账单点了没反应，只给一声否定音
			accept_event()
			return
	Sound.play("click", 0.85, 0.3) # 点在面板空白处：轻响表示点到了空处


func _input(event: InputEvent) -> void:
	# 选账单期间 Esc 取消：此时 main 的 _unhandled_input 会被模态守卫吞掉，必须在这里接
	if not stamp_mode:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		Sound.play("click")
		if not _stamp_confirm_bill.is_empty():
			_stamp_confirm_bill = {} # 先退回选账单，再按一次才关面板
			queue_redraw()
		else:
			_close_stamp_mode()
		get_viewport().set_input_as_handled()


# ---------- 绘制 ----------

func _draw() -> void:
	if prepare_time > 0.0:
		_draw_prepare_countdown()
	if slow_time > 0.0:
		_draw_effect_chip()
	if stamp_prepare_time > 0.0:
		_draw_stamp_prepare()
	if stamp_mode:
		_draw_stamp_panel()
		if not _stamp_confirm_bill.is_empty():
			_draw_stamp_confirm()
	if _toast_time > 0.0 and _toast_text != "":
		_panel(TOAST_RECT, Color(0.13, 0.09, 0.05, 0.94), 10, COLOR_GOLD, 2)
		_text_center(_toast_text, TOAST_RECT.get_center().x, TOAST_RECT.position.y + 30.0, 20, COLOR_TEXT)


func _draw_effect_chip() -> void:
	_panel(EFFECT_CHIP, Color(0.12, 0.1, 0.07, 0.94), 10, COLOR_GOLD, 2)
	var icon := EFFECT_CHIP.position + Vector2(22.0, 22.0)
	# 沙漏图标：上下两个三角 + 横梁
	draw_line(icon + Vector2(-10, -11), icon + Vector2(10, -11), COLOR_GOLD, 2.0)
	draw_line(icon + Vector2(-10, 11), icon + Vector2(10, 11), COLOR_GOLD, 2.0)
	draw_colored_polygon(PackedVector2Array([icon + Vector2(-8, -8), icon + Vector2(8, -8), icon]), COLOR_GOLD)
	draw_colored_polygon(PackedVector2Array([icon + Vector2(-8, 8), icon + Vector2(8, 8), icon]), COLOR_GOLD)
	_text("时光沙漏", EFFECT_CHIP.position + Vector2(42.0, 20.0), 16, COLOR_TEXT)
	_text("剩余 " + str(int(ceilf(slow_time))) + "s", EFFECT_CHIP.position + Vector2(42.0, 37.0), 14, COLOR_DIM)
	# 底部进度条：一眼能看出还剩多少
	var bar := Rect2(EFFECT_CHIP.position + Vector2(42.0, 40.0), Vector2(EFFECT_CHIP.size.x - 56.0, 3.0))
	draw_rect(bar, Color(0.3, 0.24, 0.16))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(slow_time / SLOW_SECONDS, 0.0, 1.0), bar.size.y)), COLOR_GOLD)


func _draw_prepare_countdown() -> void:
	var t := 1.0 - fmod(prepare_time, 1.0) # 0 → 1，用作每段的放大淡出
	var number := int(ceilf(prepare_time))
	var center := Vector2(640.0, 380.0)
	draw_circle(center, 90.0 + 18.0 * t, Color(0.0, 0.0, 0.0, 0.32))
	_text_center("准备减速", center.x, center.y - 108.0, 26, COLOR_GOLD)
	_text_center(str(number), center.x, center.y + 34.0, 110, Color(1.0, 0.9, 0.6, 0.55 + 0.45 * (1.0 - t)))


## 延期印章的 3 秒倒计时：这段时间主页面保持暂停，结束后自动打开选账单面板。
func _draw_stamp_prepare() -> void:
	var t := 1.0 - fmod(stamp_prepare_time, 1.0)
	var number := int(ceilf(stamp_prepare_time))
	var center := Vector2(640.0, 380.0)
	draw_circle(center, 96.0 + 18.0 * t, Color(0.0, 0.0, 0.0, 0.32))
	_text_center("延期印章", center.x, center.y - 112.0, 28, COLOR_GOLD)
	_text_center("准备选择账单 · 游戏暂停中", center.x, center.y - 80.0, 16, COLOR_DIM)
	_text_center(str(number), center.x, center.y + 38.0, 112, Color(1.0, 0.9, 0.6, 0.55 + 0.45 * (1.0 - t)))


func _draw_stamp_panel() -> void:
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.02, 0.015, 0.01, 0.62))
	_panel(STAMP_PANEL, Color(0.13, 0.09, 0.06, 0.98), 14, COLOR_GOLD, 2)
	_text_center("请选择一张需要延期的账单", STAMP_PANEL.get_center().x, STAMP_PANEL.position.y + 44.0, 28, COLOR_GOLD)
	_text_center("截止日期延后 " + str(STAMP_DAYS) + " 天 · 仅剩余 " + str(STAMP_WINDOW) + " 天内的账单可延期",
		STAMP_PANEL.get_center().x, STAMP_PANEL.position.y + 74.0, 16, COLOR_DIM)
	var rows_empty := true
	for row: Dictionary in _stamp_rows:
		rows_empty = false
		var bill: Dictionary = row["bill"]
		var rect: Rect2 = row["rect"]
		var stampable := bool(row.get("stampable", false))
		var hovered := stampable and rect.has_point(get_local_mouse_position())
		var bg := Color(0.19, 0.14, 0.09, 0.96)
		var border := Color(0.45, 0.35, 0.2)
		var title_color := COLOR_TEXT
		var status_color := COLOR_GOLD
		if not stampable: # 不可延期：整行置灰，避免玩家误以为可以盖章
			bg = Color(0.14, 0.12, 0.1, 0.94)
			border = Color(0.3, 0.26, 0.21)
			title_color = Color(0.52, 0.48, 0.42)
			status_color = Color(0.46, 0.42, 0.37)
		elif hovered:
			bg = Color(0.24, 0.17, 0.1, 0.96)
			border = COLOR_GOLD
		_panel(rect, bg, 8, border, 1)
		var days_left := int(bill.get("due_day", 0)) - int(host.get("game_day"))
		_text(String(bill.get("name", "账单")) + "  ¥" + str(int(bill.get("amount", 0))),
			rect.position + Vector2(18.0, 30.0), 19, title_color)
		var status := ("可延期 · 还剩 " + str(days_left) + " 天" if stampable
			else ("已逾期 · 不可延期" if bool(bill.get("overdue", false)) else "还剩 " + str(days_left) + " 天 · 不可延期"))
		_text(status, rect.position + Vector2(rect.size.x - 210.0, 30.0), 17, status_color)
	if rows_empty:
		_text_center("当前没有可延期的账单", STAMP_PANEL.get_center().x, STAMP_PANEL.position.y + 200.0, 22, COLOR_BAD)
	var cancel_hover := STAMP_CANCEL.has_point(get_local_mouse_position())
	_panel(STAMP_CANCEL, Color(0.32, 0.2, 0.1, 0.96) if cancel_hover else Color(0.24, 0.16, 0.09, 0.96), 10, COLOR_GOLD, 1)
	_text_center("关闭" if rows_empty else "取消", STAMP_CANCEL.get_center().x, STAMP_CANCEL.position.y + 32.0, 20, COLOR_TEXT)


## 二次确认框：显示账单名、金额与"延后 2 天"的确认文案，确认后才扣印章。
func _draw_stamp_confirm() -> void:
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.01, 0.01, 0.01, 0.5))
	_panel(STAMP_CONFIRM, Color(0.15, 0.1, 0.06, 0.99), 14, COLOR_GOLD, 2)
	var bill: Dictionary = _stamp_confirm_bill
	var cx := STAMP_CONFIRM.get_center().x
	_text_center("确认延期", cx, STAMP_CONFIRM.position.y + 42.0, 24, COLOR_GOLD)
	_text_center("「" + String(bill.get("name", "账单")) + "」 ¥" + str(int(bill.get("amount", 0))),
		cx, STAMP_CONFIRM.position.y + 78.0, 19, COLOR_TEXT)
	_text_center("确定将这张账单的截止日期延后 " + str(STAMP_DAYS) + " 天吗？",
		cx, STAMP_CONFIRM.position.y + 114.0, 18, COLOR_TEXT)
	var buttons := [STAMP_CONFIRM_OK, STAMP_CONFIRM_CANCEL]
	var labels := ["确认", "取消"]
	for i in range(buttons.size()):
		var rect: Rect2 = buttons[i]
		var hover := rect.has_point(get_local_mouse_position())
		_panel(rect, Color(0.36, 0.24, 0.1, 0.98) if hover else Color(0.24, 0.16, 0.09, 0.96), 10, COLOR_GOLD, 1)
		_text_center(labels[i], rect.get_center().x, rect.position.y + 29.0, 20, COLOR_TEXT)


func _font() -> Font:
	if host != null:
		var main_font: Variant = host.get("font")
		if main_font is Font:
			return main_font
	return ThemeDB.fallback_font


func _text(value: String, pos: Vector2, size: int, color: Color) -> void:
	draw_string(_font(), pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _text_center(value: String, cx: float, baseline: float, size: int, color: Color) -> void:
	var width := _font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(value, Vector2(cx - width * 0.5, baseline), size, color)


func _panel(rect: Rect2, bg: Color, radius: int, border_color := Color.TRANSPARENT, border_width := 0) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	if border_width > 0:
		style.set_border_width_all(border_width)
		style.border_color = border_color
	draw_style_box(style, rect)


# ---------- 小工具 ----------

func _hammer_slot(id: String) -> int:
	for i in range(HAMMER_SLOT_IDS.size()):
		if String(HAMMER_SLOT_IDS[i]) == id:
			return i
	return -1


func _first_empty_skill_slot() -> int:
	for i in range(skill_items.size()):
		if (skill_items[i] as Dictionary).is_empty():
			return i
	return -1


func _balance() -> int:
	if host == null:
		return 0
	var value: Variant = host.get("score")
	return int(value) if value != null else 0


func _fail(reason: String) -> Dictionary:
	Sound.play("deny") # 购买/使用失败统一一声否定音（同帧重复调用由 8ms 去重兜住）
	return {"ok": false, "reason": reason}


func _toast(text: String) -> void:
	_toast_text = text
	_toast_time = 2.2
	queue_redraw()
