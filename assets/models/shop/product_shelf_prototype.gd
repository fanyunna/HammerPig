extends Node3D
## 3D display cabinet dedicated to the game's piggy-bank varieties.

const Pig3DScript := preload("res://scripts/pig3d.gd")
const FONT_PATH := "res://assets/fonts/NotoSansSC.ttf"

var wood_dark: StandardMaterial3D
var wood: StandardMaterial3D
var wood_light: StandardMaterial3D
var brass: StandardMaterial3D
var brass_glow: StandardMaterial3D
var inset: StandardMaterial3D
var pig_type_by_id: Dictionary = {}


func _ready() -> void:
	_make_materials()
	_load_pig_types()
	_build_frame()
	_build_goods()


func _load_pig_types() -> void:
	var file := FileAccess.open("res://data/balance.json", FileAccess.READ)
	if file == null:
		push_warning("无法读取小猪陈列配置")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return
	for pig_type in parsed.get("pig_types", []):
		if pig_type is Dictionary:
			pig_type_by_id[String(pig_type.get("id", ""))] = pig_type


func _mat(color: Color, metallic := 0.0, roughness := 0.7, emission := Color.TRANSPARENT) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emission != Color.TRANSPARENT:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 0.45
	return m


func _make_materials() -> void:
	wood_dark = _mat(Color("#24170f"), 0.0, 0.9)
	wood = _mat(Color("#57371f"), 0.0, 0.82)
	wood_light = _mat(Color("#80532c"), 0.0, 0.75)
	brass = _mat(Color("#bd8b3d"), 0.78, 0.32)
	brass_glow = _mat(Color("#f0bf62"), 0.55, 0.28, Color("#e5a83c"))
	inset = _mat(Color("#163e32"), 0.05, 0.88)


func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, material: Material, _bevel := 0.025) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = node_name
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	inst.mesh = box
	inst.position = pos
	parent.add_child(inst)
	return inst


func _build_frame() -> void:
	# Tall walnut cabinet dedicated to the pig collection.
	_box(self, "Backboard", Vector3(2.82, 3.00, 0.12), Vector3(0, 1.58, -0.30), wood_dark, 0.04)
	_box(self, "LeftSide", Vector3(0.16, 3.04, 0.72), Vector3(-1.34, 1.55, 0.0), wood, 0.045)
	_box(self, "RightSide", Vector3(0.16, 3.04, 0.72), Vector3(1.34, 1.55, 0.0), wood, 0.045)
	_box(self, "Crown", Vector3(2.96, 0.18, 0.82), Vector3(0, 3.02, 0.02), wood_light, 0.045)
	_box(self, "Plinth", Vector3(2.98, 0.20, 0.84), Vector3(0, 0.12, 0.02), wood_dark, 0.035)
	_box(self, "SignPanel", Vector3(1.75, 0.34, 0.09), Vector3(0, 3.04, 0.47), wood_dark, 0.035)
	_box(self, "SignInset", Vector3(1.65, 0.25, 0.035), Vector3(0, 3.04, 0.525), brass, 0.025)
	_box(self, "SignFace", Vector3(1.57, 0.19, 0.025), Vector3(0, 3.04, 0.55), wood_light, 0.018)
	_label("ShopTitle", "小猪收藏柜", Vector3(0, 3.015, 0.572), 0.085, Color("#ffe3a3"))

	# Three broad display levels span all categories.
	var shelf_levels: Array[float] = [0.58, 1.20, 1.82]
	for row in range(shelf_levels.size()):
		var y: float = shelf_levels[row]
		_box(self, "Shelf_%d" % row, Vector3(2.56, 0.11, 0.73), Vector3(0, y, 0.015), wood_light, 0.025)
		_box(self, "ShelfFront_%d" % row, Vector3(2.60, 0.12, 0.10), Vector3(0, y, 0.40), wood, 0.02)
		_box(self, "ShelfGoldLine_%d" % row, Vector3(2.53, 0.018, 0.018), Vector3(0, y + 0.045, 0.458), brass_glow, 0.008)
		_box(self, "WarmLight_%d" % row, Vector3(2.2, 0.018, 0.035), Vector3(0, y - 0.075, 0.30), brass_glow, 0.006)

	var plaque_material := _mat(Color("#d78987"), 0.05, 0.5)
	_box(self, "PigSectionPlaque", Vector3(1.22, 0.22, 0.06), Vector3(0, 2.60, 0.43), wood_dark, 0.02)
	_box(self, "PigSectionPlaqueFace", Vector3(1.14, 0.16, 0.025), Vector3(0, 2.60, 0.475), plaque_material, 0.015)
	_label("PigSectionLabel", "七种小猪", Vector3(0, 2.585, 0.495), 0.055, Color("#fff0cf"))

	# Thin brass rails and corner studs add a shop/display-case finish.
	_box(self, "TopGoldTrim", Vector3(2.74, 0.025, 0.025), Vector3(0, 2.43, 0.405), brass, 0.008)
	for x in [-1.26, 1.26]:
		for y in [0.28, 2.82]:
			var stud := MeshInstance3D.new()
			stud.name = "BrassStud"
			var sphere := SphereMesh.new()
			sphere.radius = 0.035
			sphere.height = 0.07
			sphere.material = brass_glow
			stud.mesh = sphere
			stud.position = Vector3(x, y, 0.39)
			add_child(stud)

	# One broad felt pad spans each pig display tier.
	for row in range(shelf_levels.size()):
		var y: float = shelf_levels[row] + 0.02
		_box(self, "Felt_%d" % row, Vector3(2.48, 0.018, 0.48), Vector3(0, y, -0.005), inset, 0.018)


func _label(node_name: String, text_value: String, pos: Vector3, height: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.text = text_value
	label.font = load(FONT_PATH)
	label.font_size = 56
	label.pixel_size = height / 56.0
	label.modulate = color
	label.shaded = false
	label.double_sided = true
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = pos
	add_child(label)
	return label


func _build_goods() -> void:
	var shelf_levels: Array[float] = [0.58, 1.20, 1.82]
	_build_pig_goods(shelf_levels)


func _build_pig_goods(shelf_levels: Array[float]) -> void:
	# 七种实际游戏猪铺满三层货架，收益来自 balance.json。
	var groups := [["piggy", "stripe"], ["mini", "gold"], ["debt", "glass", "fat"]]
	for row in range(groups.size()):
		var ids: Array = groups[row]
		var shelf_y: float = shelf_levels[row]
		var crowded := ids.size() == 3
		var positions := [-0.70, 0.70] if not crowded else [-0.84, 0.0, 0.84]
		var pig_scale := 0.22 if not crowded else 0.16
		var tag_width := 1.12 if not crowded else 0.78
		for i in range(ids.size()):
			var id := String(ids[i])
			var pig_type: Dictionary = pig_type_by_id.get(id, {})
			if pig_type.is_empty():
				continue
			var x := float(positions[i])
			var pig := Pig3DScript.make_display_model(pig_type)
			pig.name = "DisplayPig_" + id
			pig.scale = pig.scale * pig_scale
			pig.position = Vector3(x, shelf_y + 0.30, 0.035)
			add_child(pig)
			var reward := int(pig_type.get("value", 0))
			var reward_text := "亏¥%d" % absi(reward) if reward < 0 else "砸¥%d" % reward
			var tag_text := "%s %s" % [String(pig_type.get("label", "小猪")), reward_text]
			_box(self, "PigPricePlate_%d_%d" % [row, i], Vector3(tag_width, 0.085, 0.035), Vector3(x, shelf_y - 0.12, 0.475), wood_dark, 0.01)
			_label("PigPrice_%d_%d" % [row, i], tag_text, Vector3(x, shelf_y - 0.12, 0.498), 0.043 if crowded else 0.050, Color("#ffe19a"))
