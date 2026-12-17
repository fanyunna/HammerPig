extends RefCounted
## Shared, resolution-independent card artwork. Animation state never changes gameplay.
const INK := Color("#38271e")
const GOLD := Color("#c59a57")
const PAPER := Color("#ead8af")
const RED := Color("#813e32")
## 翻牌时间轴（单位：秒，全部挂在 game.card_pop 上）：
## 0~0.34 黑幕淡入 + 卡背滑到位；每张错开 0.105s 依次翻转，最后一张 0.98s 翻完；
## 1.0s 之后才允许选择，避免动画没播完就被点掉。
const FLIP_START := 0.35
const FLIP_STAGGER := 0.105
const FLIP_TIME := 0.42
const READY_AT := 1.0
var hover: Array[float] = [0.0, 0.0, 0.0]
var receipt: Dictionary = {}
var receipt_age := 1.0


func tick(delta: float, mouse: Vector2, rects: Array, active: bool, age := 99.0) -> void:
	var can_pick := active and cards_ready(age)
	for i in range(hover.size()):
		var target := 1.0 if can_pick and rects[i].grow(8).has_point(mouse) else 0.0
		hover[i] = move_toward(hover[i], target, delta * 7.0)
	receipt_age = minf(1.0, receipt_age + delta)


## 卡片 i 的翻转进度：0 = 背面朝前、0.5 = 侧立、1 = 正面朝前（两端都带缓动）
func flip_progress(index: int, age: float) -> float:
	var t := clampf((age - FLIP_START - float(index) * FLIP_STAGGER) / FLIP_TIME, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func cards_ready(age: float) -> bool:
	return age >= READY_AT


func choice_rect(base: Rect2, index: int, age: float) -> Rect2:
	var t := clampf((age - index * 0.085) / 0.34, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - t, 3.0)
	return Rect2(base.position + Vector2(0, (1.0 - ease) * 105.0 - hover[index] * 13.0), base.size)


func remember(card: Dictionary) -> void:
	receipt = card.duplicate(true)
	receipt_age = 0.0


static func panel(canvas: CanvasItem, rect: Rect2, color: Color, radius := 9, border := Color.TRANSPARENT) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0.0 else 0)
	canvas.draw_style_box(style, rect)


static func text(canvas: CanvasItem, font: Font, value: String, rect: Rect2, size: int, color: Color, centered := true) -> void:
	var paragraph := TextParagraph.new()
	paragraph.width = rect.size.x
	paragraph.alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(value, font, size)
	paragraph.draw(canvas.get_canvas_item(), rect.position, color)


static func fit_text(canvas: CanvasItem, font: Font, value: String, rect: Rect2, max_size := 17, color := INK) -> void:
	var paragraph := TextParagraph.new()
	paragraph.width = rect.size.x
	paragraph.alignment = HORIZONTAL_ALIGNMENT_CENTER
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	for size in range(max_size, 10, -1):
		paragraph.clear()
		paragraph.add_string(value, font, size)
		if paragraph.get_size().y <= rect.size.y:
			break
	paragraph.draw(canvas.get_canvas_item(), rect.position, color)


static func paper(canvas: CanvasItem, rect: Rect2, highlighted := 0.0) -> void:
	panel(canvas, Rect2(rect.position + Vector2(0, 9 + highlighted * 5), rect.size), Color(0.03, 0.015, 0.01, 0.55), 11)
	panel(canvas, rect, Color("#493022"), 11, GOLD)
	var face := rect.grow(-5)
	panel(canvas, face, PAPER.lerp(Color("#f7e8c9"), highlighted * 0.5), 7)
	canvas.draw_rect(rect.grow(-12), Color("#bca073"), false, 1)
	canvas.draw_rect(rect.grow(-16), Color("#d1b787"), false, 1)
	# Deterministic, sparse paper fibres. No per-frame random shimmer.
	for i in range(23):
		var x := face.position.x + 7 + fmod(i * 47.3, face.size.x - 14)
		var y := face.position.y + 7 + fmod(i * 31.7, face.size.y - 14)
		canvas.draw_line(Vector2(x, y), Vector2(minf(x + 11, face.end.x - 6), y + 0.5), Color(0.29, 0.19, 0.09, 0.08), 1)
	for corner in [rect.position + Vector2(10,10), Vector2(rect.end.x-10, rect.position.y+10), rect.end-Vector2(10,10), Vector2(rect.position.x+10,rect.end.y-10)]:
		canvas.draw_circle(corner, 2.3, GOLD)
	if highlighted > 0:
		panel(canvas, rect.grow(-1), Color.TRANSPARENT, 10, Color(GOLD, highlighted))


static func star(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(12):
		var angle := -PI / 2.0 + i * PI / 6.0
		points.append(center + Vector2.from_angle(angle) * (radius if i % 2 == 0 else radius * 0.47))
	canvas.draw_colored_polygon(points, color)
	canvas.draw_circle(center, radius * 0.34, PAPER)


static func emblem(canvas: CanvasItem, center: Vector2, id: String, radius := 39.0) -> void:
	canvas.draw_circle(center + Vector2(0,3), radius + 4, Color("#b49a6d"))
	canvas.draw_circle(center, radius + 4, GOLD)
	canvas.draw_circle(center, radius, Color("#543c2d"))
	canvas.draw_arc(center, radius - 5, 0, TAU, 48, Color("#b59a6b"), 1.2)
	var ink := Color("#ead5a6")
	if id in ["cash", "greed", "tax", "loan", "collector", "abacus", "scrap"]:
		for j in range(3):
			var c := center + Vector2((j - 1) * 14, abs(j - 1) * 6)
			canvas.draw_circle(c, 12, GOLD)
			canvas.draw_arc(c, 9, 0, TAU, 24, ink, 1)
			canvas.draw_line(c + Vector2(0,-6), c + Vector2(0,6), Color("#6e4b29"), 2)
	elif id in ["hourglass", "swift", "spurs", "overdrive", "double"]:
		canvas.draw_line(center + Vector2(-16,-22), center + Vector2(16,-22), ink, 4)
		canvas.draw_line(center + Vector2(-16,22), center + Vector2(16,22), ink, 4)
		canvas.draw_polyline(PackedVector2Array([center+Vector2(-13,-19),center+Vector2(13,19),center+Vector2(-13,19),center+Vector2(13,-19)]), ink, 2)
		canvas.draw_circle(center+Vector2(0,12), 5, GOLD)
	elif id in ["heavy", "light", "reach", "focus", "long_handle", "frugal", "onehand", "artisan"]:
		canvas.draw_line(center + Vector2(-10,23), center + Vector2(9,-12), Color("#aa7547"), 9)
		panel(canvas, Rect2(center + Vector2(-18,-22), Vector2(40,19)), ink, 3)
		canvas.draw_line(center + Vector2(-17,-18),center + Vector2(20,-18), Color.WHITE, 1)
	else:
		star(canvas, center, 26, ink)


static func category(card: Dictionary) -> String:
	var desc := String(card.get("desc", ""))
	if desc.begins_with("代价") or String(card.get("id", "")) in ["allin","overdraft","onehand"]:
		return "危险交易"
	if desc.begins_with("任务"):
		return "赏金委托"
	if desc.begins_with("进化"):
		return "工坊改造"
	return "酒馆馈赠"


## 椭圆采样点：卡背上的猪脸/猪鼻都用它拼，避免依赖 draw_set_transform（会冲掉翻牌时的横向压缩）
static func ellipse_points(center: Vector2, rx: float, ry: float, segments := 28) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(segments):
		var angle := TAU * float(i) / float(segments)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


## 卡背中央的小猪存钱罐：粉色猪脸 + 头顶投币口，画在深褐圆盘上
static func pig_face(canvas: CanvasItem, center: Vector2, s: float = 1.0) -> void:
	var skin := Color("#f8c0ca") # 脸：柔和淡粉
	var ear_in := Color("#de8ba0") # 内耳：暗一档粉
	var snout := Color("#ee98ab") # 鼻盘：再深一档粉
	var blush := Color("#f291a6") # 腮红
	var dark := Color("#3a241d") # 五官：深褐
	# 两只猪耳：宽底外张的扇三角，耳尖朝外上方略钝；圆耳朵会像熊，尖三角又会像猫
	for sign_x in [-1.0, 1.0]:
		var ear_pts := PackedVector2Array([
			center + Vector2(10.0 * sign_x, -18.0) * s, # 耳根内侧（藏进脸后）
			center + Vector2(19.0 * sign_x, -29.5) * s, # 耳背弧
			center + Vector2(31.0 * sign_x, -28.5) * s, # 耳尖上缘
			center + Vector2(34.0 * sign_x, -22.5) * s, # 耳尖下缘
			center + Vector2(26.0 * sign_x, -7.0) * s, # 耳根外侧
			center + Vector2(17.0 * sign_x, -2.0) * s,
		])
		canvas.draw_colored_polygon(ear_pts, skin)
		var pivot: Vector2 = center + Vector2(24.0 * sign_x, -19.0) * s
		var inner_ear := PackedVector2Array()
		for p in ear_pts:
			inner_ear.append(pivot + (p - pivot) * 0.58)
		canvas.draw_colored_polygon(inner_ear, ear_in)
	# 圆脸
	canvas.draw_colored_polygon(ellipse_points(center + Vector2(0.0, 2.0) * s, 28.0 * s, 24.0 * s), skin)
	# 两团腮红
	for sign_x in [-1.0, 1.0]:
		canvas.draw_circle(center + Vector2(17.5 * sign_x, 6.0) * s, 4.6 * s, blush)
	# 头顶投币口：开在头顶正中的一条槽（不是额头上的黑杠，不然像皱眉）
	panel(canvas, Rect2(center + Vector2(-7.0, -22.8) * s, Vector2(14.0, 4.4) * s), dark, int(max(1.0, round(2.0 * s))))
	# 大眼睛：两点高光统一朝左上，眼神才一致（左右镜像高光会看成斗鸡眼）
	for sign_x in [-1.0, 1.0]:
		var eye: Vector2 = center + Vector2(10.5 * sign_x, -2.5) * s
		canvas.draw_circle(eye, 3.4 * s, dark)
		canvas.draw_circle(eye + Vector2(-1.1, -1.2) * s, 1.25 * s, Color("#fff7ec"))
		canvas.draw_circle(eye + Vector2(1.0, 1.1) * s, 0.6 * s, Color("#fff7ec"))
	# 鼻盘 + 两个椭圆鼻孔
	canvas.draw_colored_polygon(ellipse_points(center + Vector2(0.0, 11.0) * s, 11.5 * s, 8.3 * s), snout)
	for sign_x in [-1.0, 1.0]:
		canvas.draw_colored_polygon(ellipse_points(center + Vector2(3.8 * sign_x, 11.0) * s, 1.7 * s, 2.4 * s, 12), dark)


## 卡背：牛皮纸色系的褐色皮壳，内衬暖褐 + 金线，正中是一枚小猪存钱罐徽章。
## 翻到背面时看不出拿到什么，留一点悬念。
static func card_back(canvas: CanvasItem, rect: Rect2) -> void:
	panel(canvas, Rect2(rect.position + Vector2(0, 9), rect.size), Color(0.03, 0.02, 0.01, 0.55), 11)
	panel(canvas, rect, Color("#40301f"), 11, GOLD)
	var face := rect.grow(-5)
	panel(canvas, face, Color("#5e402a"), 7)
	canvas.draw_rect(rect.grow(-12), Color("#c59a57"), false, 1.5)
	canvas.draw_rect(rect.grow(-17), Color("#96714a"), false, 1)
	# 四角小圆钉，和正面的圆角钉呼应
	for corner in [rect.position + Vector2(22, 22), Vector2(rect.end.x - 22, rect.position.y + 22),
			rect.end - Vector2(22, 22), Vector2(rect.position.x + 22, rect.end.y - 22)]:
		canvas.draw_circle(corner, 3.4, GOLD)
		canvas.draw_circle(corner, 1.6, Color("#332316"))
	# 上下两条细线，框住中间的徽章
	var c := rect.get_center()
	for sign_y in [-1.0, 1.0]:
		var y: float = c.y + 88.0 * sign_y
		canvas.draw_line(Vector2(rect.position.x + 34, y), Vector2(rect.end.x - 34, y), Color("#b98a4e"), 1.0)
		canvas.draw_line(Vector2(rect.position.x + 46, y + 5.0 * sign_y), Vector2(rect.end.x - 46, y + 5.0 * sign_y), Color("#6d4e33"), 1.0)
	# 中心徽章：金环 + 深褐内盘 + 小猪存钱罐
	canvas.draw_circle(c + Vector2(0, 3), 56, Color(0.1, 0.06, 0.03, 0.55))
	canvas.draw_circle(c, 54, GOLD)
	canvas.draw_circle(c, 48, Color("#33231a"))
	canvas.draw_arc(c, 42, 0.0, TAU, 44, Color("#c9a05e"), 1.2)
	pig_face(canvas, c + Vector2(0, 1), 1.0)


func draw_choices(game, rects: Array) -> void:
	var age: float = game.card_pop
	# 黑幕慢慢压下来，而不是"啪"地一下全黑
	var veil := clampf(age / 0.26, 0.0, 1.0)
	veil = 1.0 - pow(1.0 - veil, 3.0)
	game.draw_rect(Rect2(0, 0, 1280, 800), Color(0.055, 0.025, 0.012, 0.88 * veil))
	# 标题栏跟着淡入 + 轻微下滑
	var head := clampf((age - 0.04) / 0.30, 0.0, 1.0)
	var head_ease := 1.0 - pow(1.0 - head, 3.0)
	var head_dy := (1.0 - head_ease) * -14.0
	if head_ease > 0.0:
		panel(game, Rect2(415, 113 + head_dy, 450, 58), Color(0.24, 0.16, 0.11, head_ease), 9, Color(GOLD, head_ease))
		text(game, game.font, "还债回报", Rect2(435, 123 + head_dy, 410, 40), 29, Color(0.96, 0.87, 0.67, head_ease))
		text(game, game.font, "账单已清 · 三选一强化本局", Rect2(400, 186 + head_dy, 480, 30), 17, Color(0.77, 0.67, 0.51, head_ease))
	for i in range(game.card_offers.size()):
		var card: Dictionary = game.card_offers[i]
		var deal := clampf((age - float(i) * 0.085) / 0.34, 0.0, 1.0)
		if deal <= 0.0:
			continue # 还没轮到这张牌入场：不画
		var rect := choice_rect(rects[i], i, age)
		var flip := flip_progress(i, age)
		var sx := absf(cos(flip * PI)) # 绕竖轴转：正面宽 1 → 侧立 0 → 背面宽 1
		var cx := rect.get_center().x
		if sx < 0.045:
			sx = 0.045 # 留一线卡边，别在"侧立"那一帧彻底消失
		# 以卡片中心为轴做水平压缩（text / panel / circle 全部吃 draw_set_transform）
		game.draw_set_transform(Vector2(cx * (1.0 - sx), 0.0), 0.0, Vector2(sx, 1.0))
		if flip < 0.5:
			card_back(game, rect)
		else:
			draw_card_face(game, rect, card, hover[i], i)
		game.draw_set_transform(Vector2.ZERO)
		# 翻到侧立那一刻给一条薄薄的亮边：像金属卡边反光，翻转的"转轴"才读得出来
		if sx < 0.20 and flip > 0.0 and flip < 1.0:
			var edge := 1.0 - sx / 0.20
			game.draw_rect(Rect2(cx - 2.0, rect.position.y + 8, 4.0, rect.size.y - 16), Color(1.0, 0.92, 0.74, 0.55 * edge))
		# 翻转半程时卡片略暗（背光面），过中点后亮回
		if flip > 0.0 and flip < 1.0:
			var shade := sin(flip * PI) * 0.22
			panel(game, rect, Color(0.06, 0.03, 0.02, shade), 11)
	# 选择提示等牌翻完再出现，不让玩家在动画里急着点
	var hint_a := clampf((age - (READY_AT - 0.12)) / 0.12, 0.0, 1.0)
	if hint_a > 0.0:
		text(game, game.font, "鼠标选择  /  数字键 1 · 2 · 3", Rect2(350, 698, 580, 30), 16, Color(0.77, 0.67, 0.51, hint_a))


## 卡片正面内容（原 draw_choices 里的单卡绘制）
func draw_card_face(game, rect: Rect2, card: Dictionary, hover_value: float, index: int) -> void:
	paper(game, rect, hover_value)
	var type_name := category(card)
	var seal := RED if type_name == "危险交易" else Color("#506044")
	panel(game, Rect2(rect.position + Vector2(19,20), Vector2(rect.size.x-38,29)), Color("#d9c398"), 3)
	text(game, game.font, type_name, Rect2(rect.position+Vector2(22,24), Vector2(rect.size.x-44,24)), 14, seal)
	fit_text(game, game.font, String(card.name), Rect2(rect.position+Vector2(21,61),Vector2(rect.size.x-42,57)), 24)
	emblem(game, Vector2(rect.get_center().x,rect.position.y+160), String(card.id))
	game.draw_line(rect.position+Vector2(27,218),Vector2(rect.end.x-27,rect.position.y+218),Color("#ad8d5d"),1)
	fit_text(game,game.font,String(card.desc),Rect2(rect.position+Vector2(25,232),Vector2(rect.size.x-50,94)),16)
	var button_rect := Rect2(rect.position+Vector2(22,rect.size.y-48),Vector2(rect.size.x-44,30))
	panel(game,button_rect,seal.lerp(Color("#a2753e"),hover_value*0.35),4)
	text(game,game.font,"收下 · " + str(index+1),Rect2(button_rect.position+Vector2(0,4),button_rect.size),16,Color("#f9e9c6"))


func draw_receipt(game) -> void:
	if receipt.is_empty() or receipt_age >= 0.65:
		return
	var t := receipt_age
	var fade := clampf((0.65-t)/0.2,0.0,1.0)
	var width := 330.0 + 12.0 * sin(minf(t/0.15,1.0)*PI)
	var rect := Rect2(Vector2(640-width/2.0,235-t*28),Vector2(width,84))
	panel(game,rect,Color(0.18,0.10,0.06,fade*0.96),7,Color(GOLD,fade))
	text(game,game.font,"已签收 · " + String(receipt.get("name","")),rect.grow(-14),19,Color(0.96,0.86,0.65,fade))
	game.draw_arc(rect.end-Vector2(32,24),15,0,TAU,32,Color(0.7,0.25,0.17,fade),2)
