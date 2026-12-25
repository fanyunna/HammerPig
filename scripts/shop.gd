extends Node2D
## 商店 / 背包 / 快捷栏 / 技能 / 锤子 系统（低侵入扩展层）
## 作为 main 的最上层子节点挂载，负责全部数据与 UI；main 只调少量查询/钩子接口。
## 货币统一用 main.score（余额）。

const SaloonCards = preload("res://scripts/saloon_cards.gd")
var card_skin = SaloonCards.new()
var ui_age := 1.0
var ui_notice_age := 1.0
var slot_hover: Array[float] = [0.0,0.0,0.0,0.0,0.0,0.0]

const SHOP_PATH := "res://data/shop.json"
const Icons3DScript := preload("res://scripts/shop_icons_3d.gd")
const ShelfScene := preload("res://assets/models/shop/product_shelf_prototype.tscn")

# 面板几何
const SHOP_TITLE_POS := Vector2(640, 42)
const SHOP_TABS := [Rect2(610, 132, 190, 46), Rect2(810, 132, 190, 46), Rect2(1010, 132, 190, 46)]
const SHOP_SHELF := Rect2(120, 72, 1040, 660)
const SHOP_CELLS := [Rect2(600, 198, 610, 132), Rect2(600, 347, 610, 132), Rect2(600, 496, 610, 132)]
const SHOP_DIVIDERS: Array[Rect2] = []
const SHOP_CLOSE := Rect2(540, 748, 200, 42)
const PIG_SHELF_OFFERS := [
	{"id": "piggy", "rect": Rect2(565, 520, 150, 112)},
	{"id": "wood", "rect": Rect2(565, 390, 150, 112)},
	{"id": "dots", "rect": Rect2(565, 260, 150, 112)}
]
const BACKPACK_PANEL := Rect2(240, 150, 800, 470)
const BACKPACK_CLOSE := Rect2(540, 596, 200, 46)

# 背包面板内槽位
const BP_SLOTS := [Rect2(340, 230, 120, 140), Rect2(480, 230, 120, 140), Rect2(620, 230, 120, 140)]
const QB_SLOTS := [Rect2(340, 410, 120, 140), Rect2(480, 410, 120, 140), Rect2(620, 410, 120, 140)]

# 快捷栏 HUD（平时常驻，右上角）
const QB_HUD := [Rect2(990, 128, 48, 48), Rect2(1044, 128, 48, 48), Rect2(1098, 128, 48, 48)]

var main = null
var data: Dictionary = {}
var pig_catalog: Array = []

var shop_open := false
var backpack_open := false

var hammer_stock: Array = []   # 锤子区固定目录（hammer_pool，常驻不售罄）
var skill_stock: Array = []    # 技能区固定目录（skill_pool，常驻不售罄）
var box_stock := true
var shop_tab := 0  # 当前商店标签：0=锤子区, 1=技能区

var current_hammer_id := "iron"

var backpack: Array = []        # 技能实例 Dictionary（未装配）
var quickbar: Array = [null, null, null]  # 快捷栏 3 槽，技能实例或 null

# 本局 buff
var damage_bonus_pct := 0.0
var triple_kills := 0
var triple_mult := 3.0

# 技能全局效果计时（重复释放仅刷新，不叠加）
var slow_active := 0.0
var abacus_active := 0.0

# 拖拽
var dragging := false
var drag_kind := ""
var drag_idx := -1

# 提示
var notice := ""
var notice_timer := 0.0

# 测试用：盲盒结果覆写（>=0 时强制取 box_pool 该下标）
var box_result_override := -1

# 3D 模型图标渲染器（模型缺失时 get_texture 返回 null，自动回退占位图）
var icons_3d = null
var shelf_viewport: SubViewport = null


func setup(host) -> void:
	main = host
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SHOP_PATH))
	data = raw if raw is Dictionary else {}
	var balance_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
	pig_catalog = balance_raw.get("pig_types", []) if balance_raw is Dictionary else []
	if not data.has("hammers"):
		data["hammers"] = {
			"iron": {"name": "普通铁锤", "hits": 1, "damage": 1.0, "radius": 1.0, "desc": "基础铁锤", "accent": "#c9c9cf"},
			"dual": {"name": "连打锤", "hits": 2, "damage": 0.65, "radius": 1.0, "desc": "连砸 2 次", "accent": "#ff8c3a"},
			"gravity": {"name": "重力锤", "charge": true, "charge_time": 1.0, "damage_min": 1.0, "damage_max": 3.0, "radius": 1.0, "radius_max": 1.6, "stun": 0.45, "desc": "长按蓄力", "accent": "#8b5cf6"},
			"magnet": {"name": "磁吸锤", "damage": 1.0, "radius": 1.0, "pull_radius": 150.0, "falloff_min": 0.4, "desc": "吸附小猪", "accent": "#4f8ef7"},
			# 背包里装备的三把技能锤：只作为玩法数值来源，不在本商店货架出售
			"toy": {"name": "玩具锤", "damage": 1.2, "radius": 1.0, "cooldown_mul": 0.72, "swing_speed": 1.8, "desc": "轻巧快锤", "accent": "#d9a066"},
			"shock": {"name": "电击锤", "damage": 1.5, "radius": 1.0, "cooldown_mul": 1.0, "desc": "电弧锤击", "accent": "#7fc8f8"},
			"golden": {"name": "黄金锤", "damage": 2.0, "radius": 1.0, "cooldown_mul": 1.45, "desc": "鎏金重锤", "accent": "#f2c14e"},
		}
	if not data.has("hammer_pool"):
		data["hammer_pool"] = ["dual", "gravity", "magnet"]
	if not data.has("skill_pool"):
		data["skill_pool"] = ["hourglass", "abacus"]
	if not data.has("box_pool"):
		data["box_pool"] = [{"type": "coins", "weight": 1, "amount": 25}]
	# 挂载 3D 图标渲染器：shop.json 里 model 路径为空时零开销、不影响占位图
	icons_3d = Icons3DScript.new()
	add_child(icons_3d)
	icons_3d.setup(self, data)
	_setup_shelf_viewport()
	reset_run()


func _setup_shelf_viewport() -> void:
	shelf_viewport = SubViewport.new()
	shelf_viewport.name = "ShopShelfViewport"
	shelf_viewport.size = Vector2i(1040, 660)
	shelf_viewport.own_world_3d = true
	shelf_viewport.transparent_bg = false
	shelf_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(shelf_viewport)
	shelf_viewport.add_child(ShelfScene.instantiate())


func reset_run() -> void:
	ui_age = 1.0
	ui_notice_age = 1.0
	slot_hover.assign([0.0,0.0,0.0,0.0,0.0,0.0])
	shop_open = false
	backpack_open = false
	hammer_stock = (data.get("hammer_pool", []) as Array).duplicate()
	skill_stock = (data.get("skill_pool", []) as Array).duplicate()
	box_stock = true
	shop_tab = 0
	current_hammer_id = "iron"
	backpack.clear()
	quickbar = [null, null, null]
	damage_bonus_pct = 0.0
	triple_kills = 0
	triple_mult = 3.0
	slow_active = 0.0
	abacus_active = 0.0
	dragging = false
	drag_kind = ""
	drag_idx = -1
	notice = ""
	notice_timer = 0.0
	box_result_override = -1
	queue_redraw()


func is_open() -> bool:
	return shop_open or backpack_open


# ---------- 商店 / 背包开关 ----------

func try_open_shop() -> void:
	ui_age = 0.0
	if shop_open:
		shop_open = false
		Sound.play("click")
	else:
		shop_open = true
		backpack_open = false
		shop_tab = 0 # 打开商店默认进入锤子区
		Sound.play("page", 1.25, 0.6)
	queue_redraw()


func try_open_backpack() -> void:
	ui_age = 0.0
	if backpack_open:
		backpack_open = false
		Sound.play("click")
	else:
		backpack_open = true
		shop_open = false
		Sound.play("page", 1.25, 0.6)
	queue_redraw()


func close_all() -> void:
	var was_open: bool = shop_open or backpack_open
	shop_open = false
	backpack_open = false
	if was_open:
		Sound.play("click")
	queue_redraw()


func _set_tab(tab: int) -> void:
	ui_age = 0.0
	shop_tab = clampi(tab, 0, 2)
	Sound.play("click")
	queue_redraw()


# ---------- 查询接口（main 调用） ----------

func current_hammer() -> Dictionary:
	var hammers: Dictionary = data.get("hammers", {})
	return hammers.get(current_hammer_id, hammers.get("iron", {}))


func hammer_base_damage() -> float:
	return float(current_hammer().get("damage", 1.0))


func hammer_damage_mul() -> float:
	return 1.0 + damage_bonus_pct


func pull_radius() -> float:
	return float(current_hammer().get("pull_radius", 150.0))


func falloff_min() -> float:
	return float(current_hammer().get("falloff_min", 0.4))


## 当前锤子的挥锤间隔倍率：玩具锤快、黄金锤慢（背包装备的锤子靠这张表生效）
func hammer_cooldown_mul() -> float:
	return float(current_hammer().get("cooldown_mul", 1.0))


## 当前锤子的挥锤动作速度倍率：玩具锤动作更快（动画时长 = SWING_TIME / swing_speed）
func hammer_swing_speed() -> float:
	return maxf(0.1, float(current_hammer().get("swing_speed", 1.0)))


func is_gravity() -> bool:
	return current_hammer_id == "gravity"


func speed_mul() -> float:
	if slow_active > 0.0:
		return float(data.get("skills", {}).get("hourglass", {}).get("slow_mul", 0.4))
	return 1.0


func score_mul() -> float:
	if abacus_active > 0.0:
		return float(data.get("skills", {}).get("abacus", {}).get("score_mul", 2.0))
	return 1.0


func kill_bonus_mul() -> float:
	return triple_mult if triple_kills > 0 else 1.0


func consume_kill() -> void:
	if triple_kills > 0:
		triple_kills -= 1


func skill_name(id: String) -> String:
	return String(data.get("skills", {}).get(id, {}).get("name", id))


func hammer_name(id: String) -> String:
	return String(data.get("hammers", {}).get(id, {}).get("name", id))


## 每把锤子按 shop.json 里的 price 分档定价（未配置时回退到统一 hammer_price）
func hammer_price(id: String) -> int:
	var def: Dictionary = data.get("hammers", {}).get(id, {})
	return int(def.get("price", data.get("hammer_price", 220)))


# ---------- 技能 ----------

func _make_skill(id: String) -> Dictionary:
	var cd: float = float(data.get("skills", {}).get(id, {}).get("cooldown", 10.0))
	return {"id": id, "cd": 0.0, "cd_max": cd}


func try_activate_skill(slot: int) -> void:
	Sound.play("click", 0.95, 0.6) # 按快捷栏至少先有一声按键响
	if slot < 0 or slot >= quickbar.size():
		return
	var item = quickbar[slot]
	if item == null or not (item is Dictionary):
		return
	if float(item.get("cd", 0.0)) > 0.0:
		Sound.play("deny") # 冷却中：否定音
		return
	var id := String(item.get("id", ""))
	var def: Dictionary = data.get("skills", {}).get(id, {})
	var cd: float = float(def.get("cooldown", 10.0))
	var dur: float = float(def.get("duration", 2.5))
	item["cd"] = cd
	if id == "hourglass":
		slow_active = maxf(slow_active, dur)
		Sound.play("flip")
		_notice("凝时沙漏：全场小猪移速降至 40%")
	elif id == "abacus":
		abacus_active = maxf(abacus_active, dur)
		Sound.play("cash")
		_notice("鎏金算筹：击杀得分 ×2")
	queue_redraw()


func tick(delta: float) -> void:
	slow_active = maxf(0.0, slow_active - delta)
	abacus_active = maxf(0.0, abacus_active - delta)
	for item in backpack:
		if item is Dictionary:
			item["cd"] = maxf(0.0, float(item.get("cd", 0.0)) - delta)
	for item in quickbar:
		if item is Dictionary:
			item["cd"] = maxf(0.0, float(item.get("cd", 0.0)) - delta)
	notice_timer = maxf(0.0, notice_timer - delta)


# ---------- 购买 ----------

func buy_hammer(index: int) -> void:
	if not shop_open or index < 0 or index >= hammer_stock.size():
		return
	if hammer_stock[index] == "":
		return
	var price: int = hammer_price(String(hammer_stock[index]))
	if main.score < price:
		_notice("金币不足")
		Sound.play("deny")
		return
	main.score -= price
	current_hammer_id = String(hammer_stock[index])
	_notice("已装备「" + hammer_name(current_hammer_id) + "」")
	Sound.play("cash")
	queue_redraw()


func buy_pig_type(id: String) -> void:
	if not shop_open:
		return
	var definition: Dictionary = {}
	for pig in pig_catalog:
		if String(pig.get("id", "")) == id:
			definition = pig
			break
	if definition.is_empty():
		return
	var pig_name := String(definition.get("label", "小猪"))
	if main.unlocked_pig_ids.has(id):
		_notice("「" + pig_name + "」已解锁，会在猪群刷新时出现")
		Sound.play("click", 0.95, 0.6)
		return
	var price := int(definition.get("unlock_price", 100))
	if main.score < price:
		_notice("解锁「" + pig_name + "」需要 ¥" + str(price))
		Sound.play("deny")
		return
	main.score -= price
	main.unlocked_pig_ids.append(id)
	_notice("已解锁「" + pig_name + "」！之后会加入猪群")
	Sound.play("cash")
	# 解锁猪只改变可用猪种，不直接发卡。三选一强化留给还清账单后的奖励节点。
	shop_open = false
	main.sync_cursor()
	main.queue_redraw()
	queue_redraw()


func buy_skill(index: int) -> void:
	if not shop_open or index < 0 or index >= skill_stock.size():
		return
	if skill_stock[index] == "":
		return
	var price: int = int(data.get("skill_price", 180))
	var capacity: int = int(data.get("backpack_capacity", 3))
	if main.score < price:
		_notice("金币不足")
		Sound.play("deny")
		return
	if backpack.size() >= capacity:
		_notice("背包已满，无法购买该技能道具")
		Sound.play("deny")
		return
	var sid := String(skill_stock[index])
	main.score -= price
	backpack.append(_make_skill(sid))
	_notice("已购买「" + skill_name(sid) + "」")
	Sound.play("cash")
	queue_redraw()


func buy_box() -> void:
	if not shop_open or not box_stock:
		return
	var price: int = int(data.get("box_price", 200))
	if main.score < price:
		_notice("金币不足")
		Sound.play("deny")
		return
	Sound.play("click") # 买盲盒按下：开出什么由 _roll_box 再播
	main.score -= price
	_roll_box() # 盲盒购买后立即补位（box_stock 保持 true，可继续购买）
	queue_redraw()


func _roll_box() -> void:
	var pool: Array = data.get("box_pool", [])
	if pool.is_empty():
		return
	var idx := box_result_override
	if idx < 0 or idx >= pool.size():
		idx = _weighted_pick(pool)
	var reward: Dictionary = pool[idx]
	match String(reward.get("type", "")):
		"hammer":
			var hp: Array = data.get("hammer_pool", [])
			if not hp.is_empty():
				current_hammer_id = String(hp[randi() % hp.size()])
				_notice("盲盒开出「" + hammer_name(current_hammer_id) + "」！已装备")
				Sound.play("crit")
		"skill":
			var capacity: int = int(data.get("backpack_capacity", 3))
			if backpack.size() >= capacity:
				_notice("盲盒开出技能，但背包已满，奖励作废")
				Sound.play("deny")
			else:
				var sp: Array = data.get("skill_pool", [])
				if not sp.is_empty():
					var sid := String(sp[randi() % sp.size()])
					backpack.append(_make_skill(sid))
					_notice("盲盒开出「" + skill_name(sid) + "」！已入背包")
					Sound.play("cash")
		"coins":
			var amt: int = int(reward.get("amount", 25))
			main.score += amt
			_notice("盲盒开出 +" + str(amt) + " 金币")
			Sound.play("cash")
		"damage_up":
			damage_bonus_pct = float(reward.get("pct", 0.15))
			_notice("盲盒开出：本局锤子伤害 +15%")
			Sound.play("crit")
		"triple_kill":
			triple_kills = int(reward.get("kills", 3))
			triple_mult = float(reward.get("mult", 3.0))
			_notice("盲盒开出：接下来 3 次击杀分数 ×3")
			Sound.play("crit")


func _weighted_pick(pool: Array) -> int:
	var total := 0.0
	for r in pool:
		total += float(r.get("weight", 1.0))
	var roll := randf() * total
	for i in range(pool.size()):
		roll -= float(pool[i].get("weight", 1.0))
		if roll <= 0.0:
			return i
	return pool.size() - 1


# ---------- 拖拽 ----------

func move_item(from_kind: String, from_idx: int, to_kind: String, to_idx: int) -> void:
	if from_kind == to_kind:
		Sound.play("click", 0.85, 0.3)
		return
	var capacity: int = int(data.get("backpack_capacity", 3))
	if from_kind == "backpack":
		if from_idx < 0 or from_idx >= backpack.size():
			Sound.play("click", 0.85, 0.3)
			return
		var item = backpack[from_idx]
		var displaced = quickbar[to_idx]
		backpack.remove_at(from_idx)
		if displaced != null:
			backpack.insert(mini(from_idx, backpack.size()), displaced)
		quickbar[to_idx] = item
	else:
		var item = quickbar[from_idx]
		if item == null:
			Sound.play("click", 0.85, 0.3)
			return
		if backpack.size() >= capacity:
			_notice("背包已满")
			Sound.play("deny")
			return
		backpack.insert(mini(to_idx, backpack.size()), item)
		quickbar[from_idx] = null
	Sound.play("page", 1.1, 0.5) # 放进/换位：一记纸页摩擦
	queue_redraw()


# ---------- 输入分发（main 在 shop 打开时转发） ----------

func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_on_press(get_global_mouse_position())
		else:
			_on_release(get_global_mouse_position())
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_T: try_open_shop()
			KEY_I: try_open_backpack()
			KEY_ESCAPE: close_all()
	queue_redraw()


func handle_click(point: Vector2) -> void:
	_on_press(point)
	_on_release(point)
	queue_redraw()


func _on_press(point: Vector2) -> void:
	dragging = false
	drag_kind = ""
	drag_idx = -1
	if backpack_open:
		var slot := _slot_at(point)
		if slot != null and _slot_item(slot) != null:
			dragging = true
			drag_kind = slot["kind"]
			drag_idx = slot["idx"]


func _on_release(point: Vector2) -> void:
	if shop_open:
		if SHOP_CLOSE.has_point(point):
			try_open_shop()
			return
		for offer in PIG_SHELF_OFFERS:
			var hit_rect: Rect2 = offer["rect"]
			if hit_rect.has_point(point):
				buy_pig_type(String(offer["id"]))
				return
	elif backpack_open:
		if BACKPACK_CLOSE.has_point(point):
			try_open_backpack()
			return
		if dragging:
			var slot := _slot_at(point)
			if slot != null:
				move_item(drag_kind, drag_idx, String(slot["kind"]), int(slot["idx"]))
			else:
				Sound.play("click", 0.85, 0.3)
			dragging = false
			drag_kind = ""
			drag_idx = -1
			return
	Sound.play("click", 0.85, 0.3) # 点在面板空白处：轻响，别让点击静音


func _buy_cell(index: int) -> void:
	if shop_tab == 0:
		buy_hammer(index)
	elif shop_tab == 1:
		_notice("小猪展示区暂不开放购买")
	elif shop_tab == 2:
		if index < 2:
			buy_skill(index)
		else:
			buy_box()


func _slot_at(point: Vector2) -> Dictionary:
	for i in range(BP_SLOTS.size()):
		if BP_SLOTS[i].has_point(point):
			return {"kind": "backpack", "idx": i}
	for i in range(QB_SLOTS.size()):
		if QB_SLOTS[i].has_point(point):
			return {"kind": "quickbar", "idx": i}
	return {}


func _slot_item(slot: Dictionary) -> Variant:
	var kind := String(slot.get("kind", ""))
	var idx := int(slot.get("idx", -1))
	if kind == "backpack":
		if idx >= 0 and idx < backpack.size():
			return backpack[idx]
		return null
	if idx >= 0 and idx < quickbar.size():
		return quickbar[idx]
	return null


func _notice(text: String) -> void:
	ui_notice_age = 0.0
	notice = text
	notice_timer = 1.8


# ---------- 绘制 ----------

func _process(_delta: float) -> void:
	ui_age += _delta
	ui_notice_age += _delta
	card_skin.tick(_delta, get_local_mouse_position(), SHOP_CELLS, shop_open and shop_tab == 2)
	for i in range(6):
		var rect: Rect2 = BP_SLOTS[i] if i < 3 else QB_SLOTS[i-3]
		var target := 1.0 if backpack_open and rect.has_point(get_local_mouse_position()) else 0.0
		slot_hover[i] = move_toward(slot_hover[i], target, _delta * 7.0)
	if shop_open or backpack_open:
		queue_redraw()
	elif main != null and main.phase == "playing" and not main.intro_open:
		queue_redraw()


func _draw() -> void:
	if main == null:
		return
	if shop_open:
		_draw_shop()
	if backpack_open:
		_draw_backpack()
	if notice_timer > 0.0 and notice != "":
		var glow := maxf(0.0,1.0-ui_notice_age/0.4)
		_panel(Rect2(300,704,680,52),Color("#3c281b"),7,1,SaloonCards.GOLD.lightened(glow*0.4))
		_text_center(notice, 640, 736, 20, Color("#ffe092"))


# 绘制辅助
func _text(value: String, pos: Vector2, size: int, color := Color("#f4e0b8")) -> void:
	draw_string(main.font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _text_center(value: String, cx: float, y: float, size: int, color := Color("#f4e0b8")) -> void:
	var w: float = main.font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(value, Vector2(cx - w / 2.0, y), size, color)


func _panel(rect: Rect2, color: Color, radius := 12, border := 0, border_color := Color.TRANSPARENT) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if border > 0:
		style.set_border_width_all(border)
		style.border_color = border_color
	draw_style_box(style, rect)


func _button(rect: Rect2, label: String, active := true, color := Color("#d49f59")) -> void:
	var col: Color = color if active else Color("#454b4c")
	var hovered: bool = active and rect.has_point(get_local_mouse_position())
	if hovered:
		col = col.lightened(0.16)
	_panel(rect, col, 12, 2 if hovered else 0, Color("#fff2d0"))
	var fs := 21
	var center := rect.get_center()
	var baseline: float = center.y + (main.font.get_ascent(fs) - main.font.get_descent(fs)) * 0.5
	_text_center(label, center.x, baseline, fs, Color("#252c2b"))


func _draw_quickbar_hud() -> void:
	for i in range(QB_HUD.size()):
		var rect: Rect2 = QB_HUD[i]
		var item = quickbar[i]
		if item == null or not (item is Dictionary):
			_panel(rect, Color(0.05, 0.07, 0.07, 0.55), 8, 1, Color("#4a443c"))
			_text_center(str(i + 1), rect.get_center().x, rect.get_center().y + 6, 16, Color("#6d675c"))
			continue
		var cooling: bool = float(item.get("cd", 0.0)) > 0.0
		_panel(rect, Color(0.08, 0.06, 0.05, 0.9), 8, 2, Color("#8a6a3a") if not cooling else Color("#4a443c"))
		_draw_skill_icon(rect.get_center(), 20, String(item.get("id", "")))
		if cooling:
			draw_rect(rect.grow(-2), Color(0, 0, 0, 0.55))
			_text_center(str(int(ceilf(float(item.get("cd", 0.0))))), rect.get_center().x, rect.get_center().y + 6, 15, Color("#e7a6a4"))


func _draw_shop() -> void:
	# 深色外围背景
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.03, 0.02, 0.015, 0.78))
	# 顶部：标题（居中）+ 金币（右侧，禁用 ¥ 与「余额」字样）
	_text_center("小猪陈列柜", SHOP_TITLE_POS.x, SHOP_TITLE_POS.y, 38, Color("#efbc72"))
	_draw_coin(Vector2(1000, SHOP_TITLE_POS.y), 15)
	_text("金币：" + str(main.score), Vector2(1026, SHOP_TITLE_POS.y + 9), 23, Color("#ffe092"))
	# 只显示放大的 3D 小猪货架；点击货架上的猪即可购买解锁。
	_draw_shelf()
	_draw_pig_offer_status()
	_text_center("点击货架上的猪解锁新猪种 · 解锁后加入本局猪群", 640, 726, 18, Color("#e6c789"))
	# 关闭按钮
	_button(SHOP_CLOSE, "关闭商店", true, Color("#c98d4e"))


func _draw_backpack() -> void:
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.03, 0.02, 0.015, 0.72))
	_panel(BACKPACK_PANEL, Color("#342218"), 12, 2, SaloonCards.GOLD)
	_text_center("背包 · 技能道具", 640, 186, 26, Color("#efbc72"))
	_text_center("背包（未装配，容量 " + str(int(data.get("backpack_capacity", 3))) + "）", 640, 216, 16, Color("#c9b08a"))
	for i in range(BP_SLOTS.size()):
		_draw_slot(BP_SLOTS[i], "backpack", i)
	_text_center("快捷栏（拖入后按 1 / 2 / 3 释放）", 640, 396, 16, Color("#c9b08a"))
	for i in range(QB_SLOTS.size()):
		_draw_slot(QB_SLOTS[i], "quickbar", i)
	_button(BACKPACK_CLOSE, "关闭背包")


func _draw_coin(c: Vector2, r: float) -> void:
	# 纯金币图标：圆环 + 高光，不使用任何货币符号
	draw_circle(c, r, Color("#7a4d17"))
	draw_circle(c, r * 0.84, Color("#f2c14e"))
	draw_arc(c, r * 0.55, 0, TAU, 28, Color("#b8862b"), 2.5)
	draw_circle(c + Vector2(-r * 0.28, -r * 0.28), r * 0.18, Color(1.0, 0.92, 0.6, 0.7))


func _draw_tab(rect: Rect2, index: int) -> void:
	# 选中标签高亮，未选中淡化
	var selected: bool = shop_tab == index
	var label: String = ["锤子区", "小猪区", "技能区"][index]
	var fs := 22
	var baseline: float = rect.get_center().y + (main.font.get_ascent(fs) - main.font.get_descent(fs)) * 0.5
	if selected:
		_panel(rect, Color("#7a5230"), 12, 2, Color("#efbc72"))
		_text_center(label, rect.get_center().x, baseline, fs, Color("#ffe9bd"))
	else:
		_panel(rect, Color(0.16, 0.11, 0.07, 0.85), 12)
		_text_center(label, rect.get_center().x, baseline, fs, Color("#8a7a60"))


func _draw_shelf() -> void:
	_panel(SHOP_SHELF.grow(5), Color("#24170f"), 16, 2, Color("#8a6a42"))
	if shelf_viewport != null and shelf_viewport.get_texture() != null:
		draw_texture_rect(shelf_viewport.get_texture(), SHOP_SHELF, false)
	else:
		_panel(SHOP_SHELF, Color("#163e32"), 14)
		_text_center("正在准备 3D 陈列架…", SHOP_SHELF.get_center().x, SHOP_SHELF.get_center().y, 18, Color("#e6c789"))


func _draw_pig_offer_status() -> void:
	for offer in PIG_SHELF_OFFERS:
		var id := String(offer["id"])
		var definition: Dictionary = {}
		for pig in pig_catalog:
			if String(pig.get("id", "")) == id:
				definition = pig
				break
		if definition.is_empty():
			continue
		var rect: Rect2 = offer["rect"]
		var owned: bool = main.unlocked_pig_ids.has(id)
		var label := "已解锁" if owned else "解锁 ¥" + str(int(definition.get("unlock_price", 100)))
		var bg := Color(0.12, 0.09, 0.05, 0.90) if owned else Color(0.42, 0.25, 0.09, 0.92)
		_panel(Rect2(rect.position.x, rect.end.y - 27, rect.size.x, 25), bg, 8, 1, Color("#d9ad60"))
		_text_center(label, rect.get_center().x, rect.end.y - 9, 14, Color("#ffe5ad"))


func _draw_product_list() -> void:
	if shop_tab == 1:
		_draw_pig_catalog()
		return
	for i in range(SHOP_CELLS.size()):
		var rect: Rect2 = SHOP_CELLS[i]
		if shop_tab == 2:
			SaloonCards.paper(self, rect, card_skin.hover[i])
			draw_line(rect.position+Vector2(15,16),rect.position+Vector2(15,rect.size.y-16),SaloonCards.RED,3)
		else:
			_panel(rect, Color("#38271a", 0.96), 14, 1, Color("#8a6a42"))
		var title := ""
		var desc := ""
		var price := -1
		var can_buy := false
		if shop_tab == 0:
			var hid := String(hammer_stock[i]) if i < hammer_stock.size() else ""
			var def: Dictionary = data.get("hammers", {}).get(hid, {})
			title = String(def.get("name", "锤子"))
			desc = String(def.get("desc", "升级锤子"))
			price = hammer_price(hid)
			can_buy = main.score >= price
		else:
			if i < 2:
				var sid := String(skill_stock[i]) if i < skill_stock.size() else ""
				var skill_def: Dictionary = data.get("skills", {}).get(sid, {})
				title = String(skill_def.get("name", "技能"))
				desc = String(skill_def.get("desc", "技能道具"))
				price = int(data.get("skill_price", 180))
				can_buy = main.score >= price and backpack.size() < int(data.get("backpack_capacity", 3))
			else:
				title = String(data.get("box", {}).get("name", "神秘盲盒"))
				desc = "随机获得锤子、技能或金币奖励"
				price = int(data.get("box_price", 200))
				can_buy = main.score >= price
		if shop_tab == 2:
			var reveal := clampf((ui_age - i * 0.075) / 0.25, 0.0, 1.0)
			SaloonCards.text(self,main.font,title,Rect2(rect.position+Vector2(26,22),Vector2(350,32)),23,SaloonCards.INK,false)
			SaloonCards.text(self,main.font,desc,Rect2(rect.position+Vector2(26,62),Vector2(355,56)),15,Color("#715136"),false)
			draw_line(rect.position+Vector2(26,rect.size.y-15),rect.position+Vector2(26+340*reveal,rect.size.y-15),SaloonCards.GOLD,2)
		else:
			_text(title, rect.position + Vector2(24, 40), 23, Color("#ffe2a1"))
			_text(desc, rect.position + Vector2(24, 76), 16, Color("#c9b08a"))
		if shop_tab == 1:
			var tag := Rect2(rect.end.x - 190, rect.position.y + 39, 164, 46)
			_panel(tag, Color("#4a443c"), 10)
			_text_center("展示中", tag.get_center().x, tag.get_center().y + 7, 17, Color("#d2c3a5"))
		else:
			if shop_tab == 2:
				var button_rect := Rect2(rect.end.x-202,rect.position.y+42,178,46)
				_panel(button_rect,Color("#78432e") if can_buy else Color("#776b59"),4,1,SaloonCards.GOLD)
				_text_center(("购买 " if can_buy else "需 ") + str(price) + " 金币",button_rect.get_center().x,button_rect.get_center().y+7,18,Color("#f9e9c6") if can_buy else Color("#d4c3a3"))
			else:
				_buy_button(Rect2(rect.end.x - 202, rect.position.y + 42, 178, 46), price, can_buy)


func _draw_pig_catalog() -> void:
	for i in range(pig_catalog.size()):
		var pig: Dictionary = pig_catalog[i]
		var rect := Rect2(600, 190 + i * 59, 610, 54)
		_panel(rect, Color("#38271a", 0.96), 11, 1, Color("#8a6a42"))
		var pig_name := String(pig.get("label", "小猪"))
		var value := int(pig.get("value", 0))
		var value_text := "损失 ¥%d" % absi(value) if value < 0 else "砸碎收益 ¥%d" % value
		var hp_text := "生命 %d" % int(pig.get("hp", 1))
		_text(pig_name, rect.position + Vector2(20, 23), 19, Color("#ffe2a1"))
		_text(hp_text, rect.position + Vector2(22, 43), 13, Color("#c9b08a"))
		var tag := Rect2(rect.end.x - 185, rect.position.y + 8, 166, 38)
		_panel(tag, Color("#58401e"), 9, 1, Color("#d5a94e"))
		_text_center(value_text, tag.get_center().x, tag.get_center().y + 6, 16, Color("#ffe19a"))


func _icon_shadow(ic: Vector2) -> void:
	# 图标下方投影，模拟道具摆在木架上
	_panel(Rect2(ic.x - 46, ic.y + 34, 92, 15), Color(0, 0, 0, 0.35), 8)


func _draw_shelf_hammer(cell: Rect2, index: int) -> void:
	var id := String(hammer_stock[index])
	var def: Dictionary = data.get("hammers", {}).get(id, {})
	var price: int = hammer_price(id)
	var affordable: bool = main.score >= price
	var accent := Color(String(def.get("accent", "#ffffff")))
	var ic := Vector2(cell.get_center().x, 322)
	_icon_shadow(ic)
	_draw_hammer_icon(ic, 46, id, accent)
	_text_center(String(def.get("name", "")), cell.get_center().x, 420, 22, Color("#ffe9bd"))
	_buy_button(Rect2(cell.position.x + 55, cell.end.y - 62, 190, 46), price, affordable)


func _draw_shelf_skill(cell: Rect2, index: int) -> void:
	var id := String(skill_stock[index])
	var def: Dictionary = data.get("skills", {}).get(id, {})
	var price: int = int(data.get("skill_price", 180))
	var full: bool = backpack.size() >= int(data.get("backpack_capacity", 3))
	var affordable: bool = main.score >= price and not full
	var ic := Vector2(cell.get_center().x, 322)
	_icon_shadow(ic)
	_draw_skill_icon(ic, 46, id)
	_text_center(String(def.get("name", "")), cell.get_center().x, 420, 22, Color("#ffe9bd"))
	_buy_button(Rect2(cell.position.x + 55, cell.end.y - 62, 190, 46), price, affordable)


func _draw_shelf_box(cell: Rect2) -> void:
	var price: int = int(data.get("box_price", 200))
	var affordable: bool = main.score >= price
	var ic := Vector2(cell.get_center().x, 322)
	_icon_shadow(ic)
	_draw_box_icon(ic, 50)
	_text_center(String(data.get("box", {}).get("name", "神秘盲盒")), cell.get_center().x, 420, 22, Color("#ffe9bd"))
	_buy_button(Rect2(cell.position.x + 55, cell.end.y - 62, 190, 46), price, affordable)


func _buy_button(rect: Rect2, price: int, affordable: bool) -> void:
	# 金币充足：绿色渐变（底 + 顶部高光）可点击；不足：灰色置灰、文字淡化
	var fs := 19
	var baseline: float = rect.get_center().y + (main.font.get_ascent(fs) - main.font.get_descent(fs)) * 0.5
	var label := "购买 " + str(price) + " 金币"
	if affordable:
		var base := Color("#3e8e41")
		if rect.has_point(get_local_mouse_position()):
			base = base.lightened(0.14)
		_panel(rect, base, 10)
		_panel(Rect2(rect.position.x + 3, rect.position.y + 3, rect.size.x - 6, rect.size.y * 0.45), Color(1, 1, 1, 0.16), 8)
		_text_center(label, rect.get_center().x, baseline, fs, Color("#f2fff0"))
	else:
		_panel(rect, Color("#383b3a"), 10)
		_text_center(label, rect.get_center().x, baseline, fs, Color("#83878a"))


func _cell_tip(index: int) -> String:
	if shop_tab == 0:
		var hid := String(hammer_stock[index]) if index < hammer_stock.size() else ""
		return String(data.get("hammers", {}).get(hid, {}).get("tip", ""))
	if shop_tab == 1:
		return "小猪展示区：陈列普通猪、金猪和幸运猪模型，当前版本暂不开放购买。"
	if index < 2:
		var sid := String(skill_stock[index]) if index < skill_stock.size() else ""
		return String(data.get("skills", {}).get(sid, {}).get("tip", ""))
	return String(data.get("box", {}).get("tip", ""))


func _wrap_text(text: String, size: int, max_width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var current := ""
	for ch in text:
		if ch == "\n":
			lines.append(current)
			current = ""
			continue
		if current != "" and main.font.get_string_size(current + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
			lines.append(current)
			current = ch
		else:
			current += ch
	if current != "":
		lines.append(current)
	return lines


func _draw_tooltip() -> void:
	if shop_tab == 1:
		return
	# 悬浮格子 -> 深色半透明圆角气泡 + 向上箭头，移开自动消失（每帧重绘检测鼠标）
	var mouse := get_local_mouse_position()
	var hovered := -1
	for i in range(SHOP_CELLS.size()):
		if SHOP_CELLS[i].has_point(mouse):
			hovered = i
			break
	if hovered < 0:
		return
	var tip := _cell_tip(hovered)
	if tip == "":
		return
	var fs := 14
	var lines := _wrap_text(tip, fs, 300)
	var pad := 16
	var line_h: float = main.font.get_ascent(fs) + main.font.get_descent(fs) + 6
	var bw: float = 332.0
	var bh: float = lines.size() * line_h + pad * 2
	var cell: Rect2 = SHOP_CELLS[hovered]
	var cx: float = clampf(cell.get_center().x, bw * 0.5 + 10, 1280.0 - bw * 0.5 - 10)
	var rect := Rect2(cx - bw / 2.0, cell.end.y + 14, bw, bh)
	var bg := Color(0.07, 0.06, 0.05, 0.92)
	var ax: float = clampf(cell.get_center().x, rect.position.x + 16, rect.end.x - 16)
	draw_colored_polygon(PackedVector2Array([
		Vector2(ax - 9, rect.position.y + 2),
		Vector2(ax + 9, rect.position.y + 2),
		Vector2(ax, rect.position.y - 10),
	]), bg)
	_panel(rect, bg, 12, 1, Color("#8a6a3a"))
	var ty: float = rect.position.y + pad + main.font.get_ascent(fs)
	for line in lines:
		_text(line, Vector2(rect.position.x + pad, ty), fs, Color("#f0e2c8"))
		ty += line_h


func _draw_slot(rect: Rect2, kind: String, index: int) -> void:
	var item: Variant = null
	if kind == "backpack":
		if index < backpack.size():
			item = backpack[index]
	else:
		item = quickbar[index]
	if item == null or not (item is Dictionary):
		_panel(rect, Color("#241c14"), 10, 1, Color("#4a443c"))
		_text_center(str(index + 1), rect.get_center().x, rect.get_center().y + 8, 18, Color("#6d675c"))
		return
	var cooling: bool = float(item.get("cd", 0.0)) > 0.0
	var hover_index := index if kind == "backpack" else index + 3
	SaloonCards.paper(self, rect, slot_hover[hover_index])
	SaloonCards.text(self,main.font,"技能契据",Rect2(rect.position+Vector2(4,8),Vector2(rect.size.x-8,20)),12,SaloonCards.RED)
	_draw_skill_icon(rect.get_center() + Vector2(0, -14), 36, String(item.get("id", "")))
	if cooling:
		draw_rect(rect.grow(-2), Color(0, 0, 0, 0.5))
		_panel(Rect2(rect.position+Vector2(8,72),Vector2(rect.size.x-16,23)),Color("#493226"),3)
		_text_center(str(int(ceilf(float(item.get("cd", 0.0))))) + "s", rect.get_center().x, rect.position.y + 89, 13, Color("#ffe3a3"))
	SaloonCards.fit_text(self,main.font,skill_name(String(item.get("id", ""))),Rect2(rect.position+Vector2(8,106),Vector2(rect.size.x-16,26)),14)


# 图标（程序化自绘，风格统一）
# 优先绘制 3D 模型纹理；模型未配置/加载失败时返回 false，由下方占位图兜底
func _try_draw_model(kind: String, id: String, c: Vector2, r: float) -> bool:
	if icons_3d == null:
		return false
	var tex: Texture2D = icons_3d.get_texture(kind + ":" + id)
	if tex == null:
		return false
	var s: float = r * 2.3 # 纹理边长（透明背景，视觉大小由模型取景决定）
	draw_texture_rect(tex, Rect2(c.x - s / 2.0, c.y - s / 2.0, s, s), false)
	return true


func _draw_hammer_icon(c: Vector2, r: float, id: String, accent: Color) -> void:
	if _try_draw_model("hammer", id, c, r):
		return
	_panel(Rect2(c.x - 5, c.y - r * 0.1, 10, r * 0.75), Color("#6b4a2f"), 4)
	_panel(Rect2(c.x - r * 0.55, c.y - r * 0.7, r * 1.1, r * 0.5), accent.darkened(0.3), 6)
	_panel(Rect2(c.x - r * 0.55, c.y - r * 0.7, r * 1.1, r * 0.5).grow(-3), accent, 5)
	match id:
		"dual":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.35, -r * 0.4), c + Vector2(-r * 0.1, -r * 0.55), c + Vector2(-r * 0.1, -r * 0.25)]), Color("#fff2d0"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.35, -r * 0.4), c + Vector2(r * 0.1, -r * 0.55), c + Vector2(r * 0.1, -r * 0.25)]), Color("#fff2d0"))
		"gravity":
			draw_arc(c + Vector2(0, -r * 0.45), r * 0.26, 0, TAU, 24, Color("#d8b4fe"), 2.5)
			draw_arc(c + Vector2(0, -r * 0.45), r * 0.15, 0, TAU, 24, Color("#d8b4fe"), 2.5)
		"magnet":
			draw_circle(c + Vector2(-r * 0.16, -r * 0.45), r * 0.18, Color("#4f8ef7"))
			draw_circle(c + Vector2(r * 0.16, -r * 0.45), r * 0.18, Color("#e85d5d"))
			_text_center("N", c.x - r * 0.16, c.y - r * 0.4, 13, Color.WHITE)
			_text_center("S", c.x + r * 0.16, c.y - r * 0.4, 13, Color.WHITE)


func _draw_skill_icon(c: Vector2, r: float, id: String) -> void:
	if _try_draw_model("skill", id, c, r):
		return
	match id:
		"hourglass":
			var sand := Color("#a8d8e8")
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.4, -r * 0.35), c + Vector2(r * 0.4, -r * 0.35), c]), sand)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.4, r * 0.35), c + Vector2(r * 0.4, r * 0.35), c]), sand.darkened(0.25))
			draw_arc(c, r * 0.5, 0, TAU, 24, Color("#b08a4a"), 3)
		"abacus":
			_panel(Rect2(c.x - r * 0.45, c.y + r * 0.18, r * 0.9, r * 0.2), Color("#8a6a42"), 3)
			for i in range(3):
				var x := c.x + (i - 1) * r * 0.25
				draw_line(Vector2(x, c.y - r * 0.35), Vector2(x, c.y + r * 0.2), Color("#d4a017"), 4)
				draw_circle(Vector2(x, c.y - r * 0.35), 4, Color("#ffe9a0"))


func _draw_box_icon(c: Vector2, r: float) -> void:
	if _try_draw_model("box", "box", c, r):
		return
	_panel(Rect2(c.x - r * 0.55, c.y - r * 0.45, r * 1.1, r * 0.9), Color("#5a3a20"), 8)
	for i in range(3):
		draw_line(Vector2(c.x - r * 0.5, c.y - r * 0.25 + i * r * 0.2), Vector2(c.x + r * 0.5, c.y - r * 0.25 + i * r * 0.2), Color(0.3, 0.2, 0.12), 1)
	_text_center("?", c.x, c.y + r * 0.16, int(r * 0.9), Color("#ffd76a"))
