extends Node3D
## 3D prototype of a categorized shop rack: hammers, piggy banks, and skills.

const BuiltinModels := preload("res://scripts/shop_models_builtin.gd")
const FONT_PATH := "res://assets/fonts/NotoSansSC.ttf"

var wood_dark: StandardMaterial3D
var wood: StandardMaterial3D
var wood_light: StandardMaterial3D
var brass: StandardMaterial3D
var brass_glow: StandardMaterial3D
var inset: StandardMaterial3D


func _ready() -> void:
	_make_materials()
	_build_frame()
	_build_goods()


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
	# Tall walnut cabinet divided into three product categories.
	_box(self, "Backboard", Vector3(2.82, 3.00, 0.12), Vector3(0, 1.58, -0.30), wood_dark, 0.04)
	_box(self, "LeftSide", Vector3(0.16, 3.04, 0.72), Vector3(-1.34, 1.55, 0.0), wood, 0.045)
	_box(self, "RightSide", Vector3(0.16, 3.04, 0.72), Vector3(1.34, 1.55, 0.0), wood, 0.045)
	_box(self, "Crown", Vector3(2.96, 0.18, 0.82), Vector3(0, 3.02, 0.02), wood_light, 0.045)
	_box(self, "Plinth", Vector3(2.98, 0.20, 0.84), Vector3(0, 0.12, 0.02), wood_dark, 0.035)
	_box(self, "SignPanel", Vector3(1.22, 0.34, 0.09), Vector3(0, 3.04, 0.47), wood_dark, 0.035)
	_box(self, "SignInset", Vector3(1.12, 0.25, 0.035), Vector3(0, 3.04, 0.525), brass, 0.025)
	_box(self, "SignFace", Vector3(1.06, 0.19, 0.025), Vector3(0, 3.04, 0.55), wood_light, 0.018)
	_label("ShopTitle", "赌徒补给铺", Vector3(0, 3.015, 0.572), 0.085, Color("#ffe3a3"))

	# Three broad display levels span all categories.
	var shelf_levels: Array[float] = [0.58, 1.20, 1.82]
	for row in range(shelf_levels.size()):
		var y: float = shelf_levels[row]
		_box(self, "Shelf_%d" % row, Vector3(2.56, 0.11, 0.73), Vector3(0, y, 0.015), wood_light, 0.025)
		_box(self, "ShelfFront_%d" % row, Vector3(2.60, 0.12, 0.10), Vector3(0, y, 0.40), wood, 0.02)
		_box(self, "ShelfGoldLine_%d" % row, Vector3(2.53, 0.018, 0.018), Vector3(0, y + 0.045, 0.458), brass_glow, 0.008)
		_box(self, "WarmLight_%d" % row, Vector3(2.2, 0.018, 0.035), Vector3(0, y - 0.075, 0.30), brass_glow, 0.006)

	# Full-height mullions keep the three categories legible on every tier.
	for x in [-0.44, 0.44]:
		_box(self, "SectionDivider_%s" % str(x), Vector3(0.055, 2.38, 0.60), Vector3(x, 1.70, -0.005), wood, 0.018)
		_box(self, "SectionDividerTrim_%s" % str(x), Vector3(0.016, 2.32, 0.018), Vector3(x, 1.70, 0.305), brass, 0.006)

	var section_names := ["锤子", "小猪", "技能"]
	var section_colors := [Color("#b85d3f"), Color("#d78987"), Color("#548f8b")]
	for col in range(3):
		var x := -0.88 + float(col) * 0.88
		var plaque_material := _mat(section_colors[col], 0.05, 0.5)
		_box(self, "SectionPlaque_%d" % col, Vector3(0.76, 0.22, 0.06), Vector3(x, 2.60, 0.43), wood_dark, 0.02)
		_box(self, "SectionPlaqueFace_%d" % col, Vector3(0.68, 0.16, 0.025), Vector3(x, 2.60, 0.475), plaque_material, 0.015)
		_label("SectionLabel_%d" % col, String(section_names[col]), Vector3(x, 2.585, 0.495), 0.055, Color("#fff0cf"))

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

	# Green felt pads echo the casino table; one pad for each product bay and tier.
	for row in range(shelf_levels.size()):
		for col in range(3):
			var x := -0.88 + float(col) * 0.88
			var y: float = shelf_levels[row] + 0.02
			_box(self, "Felt_%d_%d" % [row, col], Vector3(0.78, 0.018, 0.48), Vector3(x, y, -0.005), inset, 0.018)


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
	var sections := [
		[
			{"id": "dual", "name": "连打锤", "price": "220 金币"},
			{"id": "gravity", "name": "重力锤", "price": "220 金币"},
			{"id": "magnet", "name": "磁吸锤", "price": "220 金币"},
		],
		[
			{"id": "pig_normal", "name": "粉彩存钱猪", "price": "80 金币"},
			{"id": "pig_gold", "name": "金猪老板", "price": "300 金币"},
			{"id": "pig_lucky", "name": "幸运猪", "price": "180 金币"},
		],
		[
			{"id": "hourglass", "name": "凝时沙漏", "price": "180 金币"},
			{"id": "abacus", "name": "鎏金算筹", "price": "180 金币"},
			{"id": "box", "name": "神秘盲盒", "price": "200 金币"},
		],
	]
	for col in range(sections.size()):
		var x := -0.88 + float(col) * 0.88
		for row in range(3):
			var entry: Dictionary = sections[col][row]
			var shelf_y: float = shelf_levels[row]
			_box(self, "Pedestal_%d_%d" % [col, row], Vector3(0.60, 0.045, 0.32), Vector3(x, shelf_y + 0.045, 0.055), brass, 0.012)
			var item: Node3D
			if String(entry.id).begins_with("pig_"):
				item = _pig_model(String(entry.id))
			else:
				item = BuiltinModels.make_node(String(entry.id))
			if item == null:
				continue
			item.name = "Display_" + String(entry.id)
			item.scale = Vector3.ONE * (0.38 if String(entry.id).begins_with("pig_") else 0.28)
			item.position = Vector3(x, shelf_y + 0.27, 0.04)
			add_child(item)
			_label("Name_%d_%d" % [col, row], String(entry.name), Vector3(x, shelf_y - 0.11, 0.47), 0.047, Color("#ffe5b4"))
			_label("Price_%d_%d" % [col, row], String(entry.price), Vector3(x, shelf_y - 0.19, 0.47), 0.034, Color("#e6b85e"))


func _pig_model(id: String) -> Node3D:
	var root := Node3D.new()
	var body_color := Color("#e98f91")
	var snout_color := Color("#f2b0a6")
	if id == "pig_gold":
		body_color = Color("#e5a93f")
		snout_color = Color("#f4c461")
	elif id == "pig_lucky":
		body_color = Color("#7bb8b2")
		snout_color = Color("#e9a494")
	var body_mat := _mat(body_color, 0.05, 0.35)
	var snout_mat := _mat(snout_color, 0.0, 0.42)
	var dark_mat := _mat(Color("#302521"), 0.0, 0.45)
	var leg_mat := _mat(body_color.darkened(0.16), 0.0, 0.48)
	var coin_mat := _mat(Color("#ffd05a"), 0.72, 0.24)
	_sphere_piece(root, "Body", Vector3(0, 0.02, 0), Vector3(0.38, 0.29, 0.28), body_mat)
	_sphere_piece(root, "Head", Vector3(0, 0.10, 0.20), Vector3(0.25, 0.23, 0.22), body_mat)
	_sphere_piece(root, "Snout", Vector3(0, 0.035, 0.40), Vector3(0.16, 0.12, 0.085), snout_mat)
	for side in [-1.0, 1.0]:
		_sphere_piece(root, "Nostril", Vector3(side * 0.055, 0.04, 0.472), Vector3(0.024, 0.036, 0.014), dark_mat)
		_sphere_piece(root, "Eye", Vector3(side * 0.115, 0.17, 0.372), Vector3(0.032, 0.041, 0.025), dark_mat)
		_sphere_piece(root, "Ear", Vector3(side * 0.16, 0.29, 0.18), Vector3(0.075, 0.115, 0.065), body_mat)
		for fore_aft in [-1.0, 1.0]:
			_cylinder_piece(root, "Leg", Vector3(side * 0.22, -0.245, fore_aft * 0.15), 0.075, 0.045, leg_mat)
	_box(root, "CoinSlot", Vector3(0.16, 0.012, 0.04), Vector3(0, 0.31, -0.01), dark_mat, 0.0)
	if id == "pig_gold":
		_cylinder_piece(root, "Crown", Vector3(0, 0.38, 0.18), 0.10, 0.11, coin_mat)
		for side in [-1.0, 0.0, 1.0]:
			_sphere_piece(root, "CrownTip", Vector3(side * 0.07, 0.48, 0.18), Vector3(0.025, 0.065, 0.025), coin_mat)
	elif id == "pig_lucky":
		_sphere_piece(root, "LuckyCoin", Vector3(0.27, 0.18, 0.09), Vector3(0.11, 0.11, 0.035), coin_mat)
	return root


func _sphere_piece(parent: Node3D, node_name: String, pos: Vector3, scl: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 20
	mesh.rings = 12
	mesh.material = material
	var piece := MeshInstance3D.new()
	piece.name = node_name
	piece.mesh = mesh
	piece.position = pos
	piece.scale = scl
	parent.add_child(piece)


func _cylinder_piece(parent: Node3D, node_name: String, pos: Vector3, radius: float, height: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.material = material
	var piece := MeshInstance3D.new()
	piece.name = node_name
	piece.mesh = mesh
	piece.position = pos
	parent.add_child(piece)
