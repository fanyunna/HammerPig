extends RefCounted
## Shared, resolution-independent card artwork. Animation state never changes gameplay.
const INK := Color("#38271e")
const GOLD := Color("#c59a57")
const PAPER := Color("#ead8af")
const RED := Color("#813e32")
var hover: Array[float] = [0.0, 0.0, 0.0]
var receipt: Dictionary = {}
var receipt_age := 1.0


func tick(delta: float, mouse: Vector2, rects: Array, active: bool) -> void:
	for i in range(hover.size()):
		var target := 1.0 if active and rects[i].grow(8).has_point(mouse) else 0.0
		hover[i] = move_toward(hover[i], target, delta * 7.0)
	receipt_age = minf(1.0, receipt_age + delta)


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


func draw_choices(game, rects: Array) -> void:
	game.draw_rect(Rect2(0,0,1280,800), Color(0.055,0.025,0.012,0.88))
	panel(game, Rect2(415,113,450,58), Color("#3e291c"), 9, GOLD)
	text(game, game.font, "酒馆的下一手", Rect2(435,123,410,40), 29, Color("#f5dfac"))
	text(game, game.font, "三张底牌 · 选一张带走", Rect2(400,186,480,30), 17, Color("#c5ac83"))
	for i in range(game.card_offers.size()):
		var card: Dictionary = game.card_offers[i]
		var rect := choice_rect(rects[i], i, game.card_pop)
		paper(game, rect, hover[i])
		var type_name := category(card)
		var seal := RED if type_name == "危险交易" else Color("#506044")
		panel(game, Rect2(rect.position + Vector2(19,20), Vector2(rect.size.x-38,29)), Color("#d9c398"), 3)
		text(game, game.font, type_name, Rect2(rect.position+Vector2(22,24), Vector2(rect.size.x-44,24)), 14, seal)
		fit_text(game, game.font, String(card.name), Rect2(rect.position+Vector2(21,61),Vector2(rect.size.x-42,57)), 24)
		emblem(game, Vector2(rect.get_center().x,rect.position.y+160), String(card.id))
		game.draw_line(rect.position+Vector2(27,218),Vector2(rect.end.x-27,rect.position.y+218),Color("#ad8d5d"),1)
		fit_text(game,game.font,String(card.desc),Rect2(rect.position+Vector2(25,232),Vector2(rect.size.x-50,94)),16)
		var button_rect := Rect2(rect.position+Vector2(22,rect.size.y-48),Vector2(rect.size.x-44,30))
		panel(game,button_rect,seal.lerp(Color("#a2753e"),hover[i]*0.35),4)
		text(game,game.font,"收下 · " + str(i+1),Rect2(button_rect.position+Vector2(0,4),button_rect.size),16,Color("#f9e9c6"))
	text(game,game.font,"鼠标选择  /  数字键 1 · 2 · 3",Rect2(350,698,580,30),16,Color("#c5ac83"))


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
