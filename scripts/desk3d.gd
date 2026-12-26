extends SubViewport
class_name Desk3D

## 3D 赌场赌桌（背景）：全屏 SubViewport，main.gd 在 _draw() 最底层贴它的纹理。
##
## 用**透视**相机（不是正交）：有纵深收敛，看起来是"远处的桌子"，桌腿和地板也进画面。
## 透视下屏幕↔世界的换算不是线性的，用 _screen_to_desk()（project_ray_origin/normal
## 与桌面平面 y=0 求交）把屏幕像素反投影成桌面世界坐标，桌板就照它算尺寸：
## 桌板 = 猪活动区（PIG_BOUNDS）外扩一圈，所以猪始终站在桌上，不会跑出桌沿。
## 主游戏接入动态模型后持续渲染。

const VIEW_W := 1280.0
const VIEW_H := 800.0
const FOV := 48.0 # 放宽视野，保留赌场桌面的纵深和房间环境。
const PITCH := 1.082 # 俯角约62°：更明显地从上往下看桌面，接近原版砸猪视角。
static var pitch_override := 0.0 # 调试用：>0 时覆盖 PITCH（截图脚本拿它跑多角度对照原版）
static var fov_override := 0.0 # 调试用：>0 时覆盖 FOV
static var dist_override := 0.0 # 调试用：>0 时覆盖 CAM_DIST
const CAM_DIST := 10.0 # 相机到原点的距离（配合 40° 视野，透视自然不夸张）
const DESK_THICK := 0.26
const DESK_MARGIN := 0.35 # 桌板比围栏区外扩的世界余量（做桌沿）
const FLOOR_Y := -1.9

var _desk_rect := Rect2()
var _pen_rect := Rect2()
var _cam: Camera3D
var _bill_anchor := Vector3.ZERO
var _sc := 1.0 # 桌沿/道具随桌深放大的系数，_build_scene 里算出来后存下来给杂物用
var _pitch := PITCH # 实际使用的相机俯角（调试覆盖时会被改掉）
var _clutter_anchors := {} # 杂物上的锚点（世界坐标）：目前只有烟灰缸里那支烟的烟头

## 酒馆木桌由深色木纹台面、胡桃木扶手、黄铜饰线、筹码与扑克牌组成。
## 猪活动区域保持开阔；装饰贴在台面上，不会挡住点击判定。

static var _felt_tex: ImageTexture
static var _wood_tex: ImageTexture
static var _brick_tex: ImageTexture
static var _floor_tex: ImageTexture


## 酒馆地板：深浅错开的旧木板、细缝和轻微木纹，镜头拉远后仍能读出地面材质。
func _floor_texture() -> ImageTexture:
	if _floor_tex != null:
		return _floor_tex
	var image := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var grain := FastNoiseLite.new()
	grain.noise_type = FastNoiseLite.TYPE_SIMPLEX
	grain.frequency = 0.055
	var planks: Array[Color] = [
		Color("#35261c"), Color("#3d2c20"), Color("#312219"), Color("#39281c")
	]
	for py in range(256):
		var row: int = int(py / 64)
		var local_y: int = py % 64
		var offset: int = 48 if row % 2 == 1 else 0
		for px in range(256):
			var shifted_x: int = (px + offset) % 128
			if local_y < 2 or shifted_x < 2:
				image.set_pixel(px, py, Color("#211712"))
				continue
			var plank: Color = planks[(row + int((px + offset) / 128) * 3) % planks.size()]
			var n := grain.get_noise_2d(float(px) * 0.65, float(py) * 0.18) * 0.055
			var edge := 0.94 if local_y < 6 else 1.0
			image.set_pixel(px, py, Color(
				clampf(plank.r + n, 0.0, 1.0),
				clampf(plank.g + n, 0.0, 1.0),
				clampf(plank.b + n, 0.0, 1.0),
				1.0
			) * edge)
	_floor_tex = ImageTexture.create_from_image(image)
	return _floor_tex


## 酒馆砖墙：暖红棕砖、深色砂浆和错缝排列，按可重复纹理覆盖窗户所在墙面。
func _brick_wall_texture() -> ImageTexture:
	if _brick_tex != null:
		return _brick_tex
	var image := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var mortar := Color("#211813")
	var brick_colors: Array[Color] = [
		Color("#493025"), Color("#523629"), Color("#432a21"),
		Color("#593a2b"), Color("#4a3025"), Color("#42291f")
	]
	const BRICK_W := 64
	const BRICK_H := 32
	const MORTAR := 3
	for py in range(256):
		var row: int = int(py / BRICK_H)
		var offset: int = int(BRICK_W / 2) if row % 2 == 1 else 0
		var local_y: int = py % BRICK_H
		for px in range(256):
			var shifted_x: int = (px + offset) % BRICK_W
			if shifted_x < MORTAR or local_y < MORTAR:
				image.set_pixel(px, py, mortar)
				continue
			var col: int = int((px + offset) / BRICK_W)
			var brick: Color = brick_colors[(row * 3 + col * 5) % brick_colors.size()]
			var edge_shade := 0.92 if local_y > BRICK_H - 5 else 1.0
			var face_light := 1.04 if local_y < 7 else 1.0
			image.set_pixel(px, py, brick * edge_shade * face_light)
	_brick_tex = ImageTexture.create_from_image(image)
	return _brick_tex


## 台面：酒馆旧木桌 —— 深棕木纹两色 + 高频颗粒（毛糙感）+ 大块深浅（磨损压痕）
func _felt_texture() -> ImageTexture:
	if _felt_tex != null:
		return _felt_tex
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = 0.9
	var n2 := FastNoiseLite.new()
	n2.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n2.frequency = 0.02
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var dark := Color("#2b1b12")
	var light := Color("#49311e")
	for y in range(size):
		for x in range(size):
			var fuzz := n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5 # 毛绒颗粒
			var soft := n2.get_noise_2d(float(x), float(y)) * 0.5 + 0.5 # 大块深浅，模拟压痕
			img.set_pixel(x, y, dark.lerp(light, clampf(fuzz * 0.45 + soft * 0.55, 0.0, 1.0)))
	_felt_tex = ImageTexture.create_from_image(img)
	return _felt_tex


func _felt_mat(scale_u: float, scale_v: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _felt_texture()
	m.uv1_scale = Vector3(scale_u, scale_v, 1.0)
	m.roughness = 0.75 # 旧木桌：不太反光
	m.metallic = 0.0
	return m


func _plain_mat(color: Color, rough: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	return m


func _gold_mat() -> StandardMaterial3D:
	return _plain_mat(Color("#c9a227"), 0.34, 0.72)


## 桌面上的一个扁圆盘子（筹码/下注圈用），厚度薄到不影响猪的行走视觉
func _add_disc(pos: Vector3, radius: float, thick: float, mat: Material, parent: Node3D = null) -> void:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = thick
	mesh.radial_segments = 20
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	(parent if parent != null else self).add_child(node)


func _add_box(pos: Vector3, size: Vector3, mat: Material, rot_y := 0.0, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation.y = rot_y
	(parent if parent != null else self).add_child(node)
	return node


func _add_cylinder(pos: Vector3, top_radius: float, bottom_radius: float, height: float, mat: Material, parent: Node3D = null, rotation := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 24
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation = rotation
	(parent if parent != null else self).add_child(node)
	return node


func _add_sphere(pos: Vector3, radius: float, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	(parent if parent != null else self).add_child(node)
	return node


func _add_ring(pos: Vector3, radius: float, mat: Material, tube := 0.012, parent: Node3D = null) -> void:
	var node := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.01, radius - tube)
	mesh.outer_radius = radius
	mesh.rings = 64
	mesh.ring_segments = 8
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation.x = PI / 2.0
	(parent if parent != null else self).add_child(node)


func _add_chip_stack(x: float, z: float, count: int, mats: Array[Material], parent: Node3D = null, base_y := 0.045) -> void:
	for i in range(count):
		var y := base_y + float(i) * 0.045
		var mat: Material = mats[i % mats.size()]
		_add_disc(Vector3(x, y, z), 0.15, 0.04, mat, parent)
		_add_box(Vector3(x, y + 0.021, z - 0.09), Vector3(0.055, 0.006, 0.022), _plain_mat(Color("#f2e8ce"), 0.6), 0.0, parent)


func _ready() -> void:
	size = Vector2i(int(VIEW_W), int(VIEW_H))
	transparent_bg = true # 桌子以外露出 2D 背景
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE


## pen_rect：小猪活动区（= main.gd 的 PIG_BOUNDS），桌板尺寸按它反投影算出。
## desk_rect 现在只作参考（2D 回退用的桌面矩形），3D 桌板不按它对齐。
func build(desk_rect: Rect2, pen_rect: Rect2) -> void:
	_desk_rect = desk_rect
	_pen_rect = pen_rect
	_build_scene()
	render_target_update_mode = SubViewport.UPDATE_ONCE


## 屏幕点 → 桌面平面（y=0）上的世界点
func _screen_to_desk(p: Vector2) -> Vector3:
	var origin := _cam.project_ray_origin(p)
	var dir := _cam.project_ray_normal(p)
	if absf(dir.y) < 0.0001:
		return Vector3(origin.x, 0.0, origin.z)
	return origin + dir * (-origin.y / dir.y)


## 原桌面账单堆中心的历史锚点（纸堆已移除，接口保留兼容）。
func bill_screen_position() -> Vector2:
	if _cam == null:
		return Vector2(112.0, 575.0)
	return _cam.unproject_position(_bill_anchor)


## 木纹：沿 x 方向的年轮条纹 + 噪声扭曲 + 细纤维，现场生成，不依赖外部贴图
func _wood_texture() -> ImageTexture:
	if _wood_tex != null:
		return _wood_tex
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = 0.03
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var dark := Color("#422d1d")
	var light := Color("#5b3e27")
	for y in range(size):
		for x in range(size):
			# 年轮：沿 x 方向的长条，低频噪声缓慢扭曲（扭曲幅度太大就成蛇皮了）
			var warp := n.get_noise_2d(float(x) * 0.03, float(y) * 0.015) * 1.6
			var rings := pow(sin(float(y) * 0.22 + warp) * 0.5 + 0.5, 1.4)
			# 木纤维：沿 x 延伸的细线 —— x 方向低频、y 方向高频才对
			var grain := n.get_noise_2d(float(x) * 0.4, float(y) * 2.5) * 0.06
			img.set_pixel(x, y, dark.lerp(light, clampf(rings + grain, 0.0, 1.0)))
	_wood_tex = ImageTexture.create_from_image(img)
	return _wood_tex


func _wood_mat(scale_u: float, scale_v: float, rough := 0.62) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _wood_texture()
	m.uv1_scale = Vector3(scale_u, scale_v, 1.0)
	m.roughness = rough
	m.metallic = 0.0
	return m


func _build_scene() -> void:
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = FOV
	var pitch := pitch_override if pitch_override > 0.0 else PITCH
	_pitch = pitch
	var dist := dist_override if dist_override > 0.0 else CAM_DIST
	var fov := fov_override if fov_override > 0.0 else FOV
	_cam.fov = fov
	_cam.position = Vector3(0.0, dist * sin(pitch), dist * cos(pitch))
	_cam.look_at_from_position(_cam.position, Vector3.ZERO)
	_cam.current = true
	add_child(_cam)
	_cam.force_update_transform()

	var key := DirectionalLight3D.new()
	key.position = Vector3(4.0, 7.0, 5.0)
	key.look_at_from_position(key.position, Vector3.ZERO)
	key.light_color = Color("#ffe0ba")
	key.light_energy = 0.88
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 22.0
	key.shadow_opacity = 0.68
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.position = Vector3(-5.0, 3.0, -3.0)
	fill.look_at_from_position(fill.position, Vector3.ZERO)
	fill.light_color = Color("#d4b18b")
	fill.light_energy = 0.21
	add_child(fill)
	var room_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8d7155")
	environment.ambient_light_energy = 0.297
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.78
	room_environment.environment = environment
	add_child(room_environment)

	# 地板：铺满桌面四周，深暖木色和酒馆墙面、桌框统一。
	var floor_node := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(80.0, 80.0)
	floor_node.mesh = floor_mesh
	floor_node.position.y = FLOOR_Y
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = _floor_texture()
	fm.albedo_color = Color.WHITE
	fm.uv1_scale = Vector3(5.0, 5.0, 1.0)
	fm.roughness = 0.9
	floor_node.material_override = fm
	add_child(floor_node)

	# 背景墙：桌子后方的竖直墙面 —— 顶部露出的是“墙”而不是虚空/天花板，
	# 桌子落地在房间里（用户反馈：背景像天花板、桌子像悬空）。
	# 位置/尺寸在桌板算出来之后定（要贴着桌沿后方），先建节点后摆位。
	var wall := MeshInstance3D.new()
	var wall_mesh := PlaneMesh.new()
	wall_mesh.size = Vector2(80.0, 8.0)
	wall.mesh = wall_mesh
	wall.rotation.x = PI / 2.0 # PlaneMesh 默认朝上，转 90° 正面朝相机(+z)
	var wm := StandardMaterial3D.new()
	wm.albedo_texture = _brick_wall_texture()
	wm.uv1_scale = Vector3(18.0, 3.0, 1.0)
	wm.roughness = 0.94
	wall.material_override = wm
	add_child(wall)

	# 踢脚线：墙根一条深色横带，墙和地板的交界才不会糊成一片
	var skirt := MeshInstance3D.new()
	var skirt_mesh := BoxMesh.new()
	skirt_mesh.size = Vector3(80.0, 0.42, 0.10)
	skirt.mesh = skirt_mesh
	skirt.material_override = _plain_mat(Color("#120a06"), 0.85)
	add_child(skirt)

	# 桌板投影控制在画面内侧，给四条桌沿和角部装饰留出完整安全边距。
	# Match the reference framing: the tabletop fills almost the whole image, with a
	# narrow band above it reserved for the lower part of the rear window.
	var area := Rect2(55.0, 145.0, VIEW_W - 110.0, VIEW_H - 240.0)
	var frame := _desk_frame(area) # 桌板本体
	var desk_w: float = frame.w * 0.92
	frame["w"] = desk_w
	var desk_d: float = frame.d
	var desk_cz: float = frame.cz
	# 俯角越浅，同一屏幕矩形反投影出的世界尺度越大——桌沿/装饰尺寸必须跟着放大，
	# 否则宽视野下 0.34m 的桌沿会显得过薄。
	var sc := clampf(desk_d / 5.5, 1.0, 3.0)
	_sc = sc
	var thick: float = DESK_THICK * sc
	# 墙贴着桌子后方 1.4m，踢脚线压在墙根
	wall.position = Vector3(0.0, 0.6, desk_cz - desk_d / 2.0 - 1.7)
	skirt.position = Vector3(0.0, FLOOR_Y + 0.21, desk_cz - desk_d / 2.0 - 1.64)
	_build_wall_window(Vector3(0.0, 2.25, wall.position.z + 0.88), desk_w * 0.92)
	var top := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(desk_w, thick, desk_d)
	top.mesh = box
	top.material_override = _wood_mat(desk_w / 1.2, desk_d / 1.2, 0.42)
	top.position = Vector3(0.0, -thick / 2.0, desk_cz)
	add_child(top)

	# 深色木台面：略微内缩，让外圈胡桃木桌沿和黄铜细线露出来。
	var felt := MeshInstance3D.new()
	var felt_box := BoxMesh.new()
	felt_box.size = Vector3(desk_w - 0.42 * sc, 0.035 * sc, desk_d - 0.42 * sc)
	felt.mesh = felt_box
	felt.material_override = _felt_mat(desk_w / 1.2, desk_d / 1.2)
	felt.position = Vector3(0.0, 0.012 * sc, desk_cz)
	add_child(felt)

	# 深色木质桌沿/扶手，围住整张赌桌。
	var rim := MeshInstance3D.new()
	var rim_box := BoxMesh.new()
	rim_box.size = Vector3(desk_w + 0.28 * sc, thick * 0.65, desk_d + 0.28 * sc)
	rim.mesh = rim_box
	rim.material_override = _wood_mat(desk_w / 1.2, desk_d / 1.2, 0.38)
	rim.position = top.position + Vector3(0.0, -thick * 0.34, 0.0)
	add_child(rim)
	var rail_mat := _wood_mat(desk_w / 1.2, desk_d / 1.2, 0.34)
	var gold := _gold_mat()
	var rail_y := 0.07 * sc
	var rail_z := desk_d / 2.0 - 0.06 * sc
	var rail_x := desk_w / 2.0 - 0.06 * sc
	_add_box(Vector3(0.0, rail_y, desk_cz - rail_z), Vector3(desk_w + 0.08 * sc, 0.10 * sc, 0.30 * sc), rail_mat)
	_add_box(Vector3(0.0, rail_y, desk_cz + rail_z), Vector3(desk_w + 0.08 * sc, 0.10 * sc, 0.30 * sc), rail_mat)
	_add_box(Vector3(-rail_x, rail_y, desk_cz), Vector3(0.30 * sc, 0.10 * sc, desk_d - 0.28 * sc), rail_mat)
	_add_box(Vector3(rail_x, rail_y, desk_cz), Vector3(0.30 * sc, 0.10 * sc, desk_d - 0.28 * sc), rail_mat)
	_add_box(Vector3(0.0, rail_y + 0.053 * sc, desk_cz - rail_z + 0.16 * sc), Vector3(desk_w - 0.12 * sc, 0.012 * sc, 0.018 * sc), gold)
	_add_box(Vector3(0.0, rail_y + 0.053 * sc, desk_cz + rail_z - 0.16 * sc), Vector3(desk_w - 0.12 * sc, 0.012 * sc, 0.018 * sc), gold)
	_add_box(Vector3(-rail_x + 0.16 * sc, rail_y + 0.053 * sc, desk_cz), Vector3(0.018 * sc, 0.012 * sc, desk_d - 0.40 * sc), gold)
	_add_box(Vector3(rail_x - 0.16 * sc, rail_y + 0.053 * sc, desk_cz), Vector3(0.018 * sc, 0.012 * sc, desk_d - 0.40 * sc), gold)

	# 装饰沿桌沿内侧摆放；桌面物件保持缩小，给中央猪群留足活动空间。
	_decorate(frame, sc) # 道具按实际桌沿摆放，桌面收进画幅后不会漂到桌外。
	_build_clutter() # 颓废杂物：烟灰缸/空酒瓶/泡面桶/纸团/易拉罐，按屏幕坐标摆在猪活动区之外

	# 四根结实的锥形木腿配深色脚套；降低桌高后腿部能进入当前画面。
	var leg_h := -FLOOR_Y - thick + 0.1
	var leg_mat := _wood_mat(1.5, 1.5, 0.7)
	leg_mat.albedo_color = Color("#59402c")
	var foot_mat := _plain_mat(Color("#493321"), 0.62, 0.12)
	for i in range(4):
		var sx := -1.0 if i % 2 == 0 else 1.0
		var sz := -1.0 if i < 2 else 1.0
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.24 * sc
		lm.bottom_radius = 0.18 * sc
		lm.height = leg_h
		lm.radial_segments = 12
		leg.mesh = lm
		leg.material_override = leg_mat
		var leg_x := sx * (desk_w / 2.0 - 0.32 * sc)
		var leg_z := desk_cz + sz * (desk_d / 2.0 + (0.05 if sz > 0.0 else -0.22) * sc)
		leg.position = Vector3(
			leg_x,
			FLOOR_Y + leg_h / 2.0,
			leg_z
		)
		add_child(leg)
		_add_cylinder(Vector3(leg_x, FLOOR_Y + 0.06 * sc, leg_z), 0.15 * sc, 0.17 * sc, 0.10 * sc, foot_mat)


## 桌后墙上的酒馆窗：深色木框、四格冷色玻璃和宽窗台，镜头侧有微弱反光。
func _build_wall_window(center: Vector3, window_width: float) -> void:
	var wood := _plain_mat(Color("#24170f"), 0.72)
	var trim := _plain_mat(Color("#49301f"), 0.58)
	var glass := _plain_mat(Color("#31434a"), 0.32, 0.08)
	glass.emission_enabled = true
	glass.emission = Color("#203742")
	glass.emission_energy_multiplier = 0.18
	var glint := _plain_mat(Color("#9cb9ad"), 0.22, 0.08)
	glint.emission_enabled = true
	glint.emission = Color("#668d9a")
	glint.emission_energy_multiplier = 0.08
	var scale_factor := clampf(window_width / 9.0, 0.75, 1.5)
	var w := window_width
	var h := 2.25
	# The window runs almost the full length of the table. Keep it vertical on the
	# back wall; its upper half rises out of the play framing so only the lower band reads.
	var window_root := Node3D.new()
	window_root.name = "WallWindow"
	window_root.position = center
	add_child(window_root)
	# recessed dark backing and four cool panes
	_add_box(Vector3.ZERO, Vector3(w, h, 0.16), wood, 0.0, window_root)
	var pane_w := w * 0.5 - 0.16 * scale_factor
	var pane_h := h * 0.5 - 0.16 * scale_factor
	for row in range(2):
		for col in range(2):
			var px := (float(col) - 0.5) * (pane_w + 0.10 * scale_factor)
			var py := (0.5 - float(row)) * (pane_h + 0.10 * scale_factor)
			_add_box(Vector3(px, py, 0.095 * scale_factor), Vector3(pane_w, pane_h, 0.035 * scale_factor), glass, 0.0, window_root)
	# broad casing, central muntins and a projecting sill give the window a readable silhouette
	var side := 0.17 * scale_factor
	_add_box(Vector3(-w / 2.0 - side / 2.0, 0.0, 0.14), Vector3(side, h + side * 2.0, 0.23), trim, 0.0, window_root)
	_add_box(Vector3(w / 2.0 + side / 2.0, 0.0, 0.14), Vector3(side, h + side * 2.0, 0.23), trim, 0.0, window_root)
	_add_box(Vector3(0.0, h / 2.0 + side / 2.0, 0.14), Vector3(w + side * 2.0, side, 0.23), trim, 0.0, window_root)
	_add_box(Vector3(0.0, -h / 2.0 - side / 2.0, 0.14), Vector3(w + side * 2.0, side, 0.23), trim, 0.0, window_root)
	_add_box(Vector3(0.0, 0.0, 0.16), Vector3(0.075 * scale_factor, h, 0.20), wood, 0.0, window_root)
	_add_box(Vector3(0.0, 0.0, 0.16), Vector3(w, 0.075 * scale_factor, 0.20), wood, 0.0, window_root)
	_add_box(Vector3(0.0, -h / 2.0 - side * 1.25, 0.22), Vector3(w + side * 2.8, 0.16 * scale_factor, 0.48 * scale_factor), wood, 0.0, window_root)
	# a narrow reflected streak on one pane helps the glass read at the game's camera distance
	_add_box(Vector3(-w * 0.27, h * 0.20, 0.125), Vector3(0.035 * scale_factor, h * 0.22, 0.012), glint, -0.16, window_root)


## 桌板大小按给定的屏幕矩形反投影（透视下屏幕↔世界非线性，见 _screen_to_desk）。
func _desk_frame(area: Rect2) -> Dictionary:
	var tl := _screen_to_desk(area.position)
	var bl := _screen_to_desk(area.position + Vector2(0.0, area.size.y))
	var half_w := maxf(absf(tl.x), absf(bl.x)) + DESK_MARGIN
	return {
		"w": half_w * 2.0,
		"d": absf(bl.z - tl.z) + DESK_MARGIN * 2.0,
		"cz": (tl.z + bl.z) / 2.0,
	}


## 桌面道具的基准高度：略高于深色木台面（felt 顶面约 y=0.0415），避免物件陷进桌面。
const PROP_Y := 0.045


## 屏幕像素 → 桌面世界坐标（y 取 PROP_Y）。道具一律按屏幕位置摆放，
## 透视下不会因为反投影/缩放补偿把桌边道具挤到画面外。
func _screen_anchor(sx: float, sy: float) -> Vector3:
	var p := _screen_to_desk(Vector2(sx, sy))
	return Vector3(p.x, PROP_Y, p.z)


## 一个道具组：position=桌面落点，rotation.y=朝向，子件全部用组内局部坐标搭建。
func _prop(pos: Vector3, rot_y: float, parent: Node3D) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	node.rotation.y = rot_y
	parent.add_child(node)
	return node


## 道具底下的接触阴影：半透明深色扁圆片，让物件“贴”在桌面上而不是浮着。
func _add_contact_shadow(parent: Node3D, rx: float, rz: float) -> void:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 0.006
	mesh.radial_segments = 28
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.04, 0.025, 0.015, 0.34)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = mat
	node.position = Vector3(0.0, 0.005, 0.0)
	node.scale = Vector3(rx, 1.0, rz)
	parent.add_child(node)


## 赌桌的桌面装饰：沿四条桌边一圈摆放——远侧台灯/旧报纸/收音机/筹码扑克，
## 左右两侧茶杯碟、计算器、烟灰缸，近侧摊开的旧报纸、钢笔、火柴盒和散落金币。
## 中央猪活动区（PIG_BOUNDS，屏幕 270..1010 × 320..630）保持开阔不放道具。
func _decorate(_frame: Dictionary, _sc := 1.0) -> void:
	var decor := Node3D.new()
	decor.name = "DeskDecor"
	add_child(decor)

	# 远侧桌沿的四枚黄铜嵌环（原有识别元素，压在远侧台面上）。
	var gold_mat := _gold_mat()
	for i in range(4):
		var edge_x := lerpf(-5.45, 5.45, float(i) / 3.0)
		_add_ring(Vector3(edge_x, PROP_Y + 0.004, -3.92), 0.10, gold_mat, 0.007, decor)

	# ── 远侧（屏幕上方）：台灯 · 旧报纸 · 收音机 · 牌与筹码 ──
	_build_desk_lamp(_screen_anchor(170, 276), decor, 0.76)
	# 远侧中部留给钱堆：原来这里的报纸和收音机会被硬币压住/挤在一起，已移走（近侧报纸保留）
	_build_cards(_screen_anchor(1166, 190), decor, -0.22)
	var chip_mats: Array[Material] = [
		_plain_mat(Color("#a63832"), 0.45),
		_plain_mat(Color("#233e70"), 0.45),
		_plain_mat(Color("#262624"), 0.5),
		_plain_mat(Color("#c9973a"), 0.42),
	]
	var chip_a := _screen_anchor(1194, 232)
	_add_chip_stack(chip_a.x, chip_a.z, 5, chip_mats, decor, PROP_Y + 0.02)
	var chip_b := _screen_anchor(1168, 254)
	_add_chip_stack(chip_b.x, chip_b.z, 3, chip_mats, decor, PROP_Y + 0.02)
	for i in range(3):
		var cpos := _screen_anchor(886.0 + float(i) * 28.0, 192.0 + float(i % 2) * 15.0)
		_add_disc(Vector3(cpos.x, PROP_Y + 0.018, cpos.z), 0.095, 0.032, gold_mat, decor)

	# ── 左侧（屏幕左边）：茶杯碟 · 计算器 ──
	_build_teacup(_screen_anchor(100, 344), decor, 0.55, Color("#a8641f"), true)
	_build_calculator(_screen_anchor(96, 484), decor, -0.10)

	# ── 右侧（屏幕右边）：茶杯碟 · 烟灰缸 ──
	_build_teacup(_screen_anchor(1196, 362), decor, -0.55, Color("#3a2318"), true)
	_build_ashtray(_screen_anchor(1212, 506), decor, 0.35)

	# ── 近侧（屏幕下方）：摊开的旧报纸 · 钢笔 · 火柴盒 · 零散金币 ──
	_build_newspaper(_screen_anchor(392, 664), decor, 0.10, 0.92, 2)
	_build_pen(_screen_anchor(566, 694), decor, -0.30)
	_build_matchbox(_screen_anchor(1092, 684), decor, 0.35)
	var nc0 := _screen_anchor(1160, 694)
	_add_disc(Vector3(nc0.x, PROP_Y + 0.018, nc0.z), 0.10, 0.034, gold_mat, decor)
	var nc1 := _screen_anchor(1192, 676)
	_add_disc(Vector3(nc1.x, PROP_Y + 0.018, nc1.z), 0.095, 0.032, gold_mat, decor)
	var nc2 := _screen_anchor(1228, 692)
	_add_disc(Vector3(nc2.x, PROP_Y + 0.018, nc2.z), 0.10, 0.034, gold_mat, decor)
	var near_chip := _screen_anchor(218, 666)
	_add_chip_stack(near_chip.x, near_chip.z, 3, chip_mats, decor, PROP_Y + 0.02)

	# ── 左上角账单纸堆已移除：保留原世界锚点，兼容 bill_screen_position() ──
	var bill_base := Vector3(-7.44, PROP_Y, -3.65)
	_bill_anchor = bill_base + Vector3(0.06, 0.055, 0.08)


func _build_desk_lamp(base: Vector3, parent: Node3D, scale_factor: float) -> void:
	var root := _prop(base, 0.0, parent)
	_add_contact_shadow(root, 0.40, 0.40)
	var brass := _plain_mat(Color("#b08a3c"), 0.30, 0.72)
	var dark_metal := _plain_mat(Color("#202126"), 0.36, 0.62)
	var shade_mat := _plain_mat(Color("#1f5a45"), 0.22, 0.30) # 银行家台灯墨绿灯罩
	shade_mat.emission_enabled = true
	shade_mat.emission = Color("#123d2d")
	shade_mat.emission_energy_multiplier = 0.25
	var bulb_mat := _plain_mat(Color("#ffdf9c"), 0.2, 0.0)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color("#ffbd63")
	bulb_mat.emission_energy_multiplier = 1.4
	_add_cylinder(Vector3(0.0, 0.045, 0.0), 0.27, 0.31, 0.09, dark_metal, root)
	_add_ring(Vector3(0.0, 0.093, 0.0), 0.25, brass, 0.016, root)
	_add_cylinder(Vector3(0.0, 0.43, 0.0), 0.038, 0.046, 0.70, brass, root, Vector3(0.0, 0.0, -0.12))
	_add_sphere(Vector3(0.0, 0.78, -0.08), 0.08, brass, root)
	_add_cylinder(Vector3(0.0, 0.90, -0.10), 0.14, 0.37, 0.25, shade_mat, root, Vector3(0.0, 0.0, -0.18))
	_add_ring(Vector3(0.045, 0.835, -0.135), 0.355, brass, 0.022, root) # 灯罩下沿黄铜圈
	_add_sphere(Vector3(0.0, 0.74, -0.12), 0.10, bulb_mat, root)
	var lamp_light := SpotLight3D.new()
	lamp_light.name = "WarmDeskLamp"
	lamp_light.light_color = Color("#ffd09a")
	lamp_light.light_energy = 1.95
	lamp_light.spot_range = 4.8 * scale_factor
	lamp_light.spot_angle = 58.0
	lamp_light.shadow_enabled = false
	lamp_light.position = Vector3(0.0, 0.76, -0.12)
	lamp_light.rotation.x = -1.05 # 灯光朝桌面中央下压
	root.add_child(lamp_light)


## 旧式胡桃木壳收音机：顶面左侧圆形扬声器网罩、右侧刻度盘和旋钮，提手 + 拉杆天线。
func _build_radio(base: Vector3, parent: Node3D, rot_y := 0.0) -> void:
	var root := _prop(base, rot_y, parent)
	_add_contact_shadow(root, 0.92, 0.40)
	var body := _plain_mat(Color("#3b2a1d"), 0.55, 0.08)
	var body_top := _plain_mat(Color("#4a3524"), 0.50, 0.08)
	var brass := _gold_mat()
	var grille := _plain_mat(Color("#c9b58a"), 0.78)
	var hole := _plain_mat(Color("#1d1712"), 0.9)
	var dial_bg := _plain_mat(Color("#e6d8b4"), 0.7)
	var needle := _plain_mat(Color("#b03a2e"), 0.6)
	var silver := _plain_mat(Color("#b9b3a4"), 0.3, 0.6)
	# 机身（1.55 宽 × 0.50 高 × 0.52 深）
	_add_box(Vector3(0.0, 0.26, 0.0), Vector3(1.55, 0.50, 0.52), body, 0.0, root)
	_add_box(Vector3(0.0, 0.52, 0.0), Vector3(1.47, 0.03, 0.44), body_top, 0.0, root)
	# 顶面左半：圆形扬声器网罩（米色布 + 黄铜圈 + 深色孔点）
	_add_cylinder(Vector3(-0.42, 0.540, 0.0), 0.20, 0.20, 0.02, grille, root)
	_add_ring(Vector3(-0.42, 0.553, 0.0), 0.20, brass, 0.020, root)
	for r in range(3):
		for c in range(3):
			_add_sphere(Vector3(-0.42 + (float(c) - 1.0) * 0.095, 0.553, (float(r) - 1.0) * 0.095), 0.020, hole, root)
	# 顶面右半：刻度盘（米色底 + 红色指针 + 刻度线）与两个旋钮
	_add_box(Vector3(0.28, 0.542, -0.06), Vector3(0.46, 0.014, 0.16), dial_bg, 0.0, root)
	for i in range(5):
		_add_box(Vector3(0.10 + float(i) * 0.085, 0.551, -0.06), Vector3(0.008, 0.006, 0.055), hole, 0.0, root)
	_add_box(Vector3(0.205, 0.552, -0.06), Vector3(0.022, 0.008, 0.15), needle, 0.0, root)
	_add_cylinder(Vector3(0.20, 0.565, 0.115), 0.060, 0.066, 0.05, brass, root)
	_add_cylinder(Vector3(0.38, 0.565, 0.115), 0.046, 0.050, 0.05, hole, root)
	# 提手：两根立柱 + 横杆
	_add_box(Vector3(-0.58, 0.62, 0.17), Vector3(0.05, 0.22, 0.05), brass, 0.0, root)
	_add_box(Vector3(0.58, 0.62, 0.17), Vector3(0.05, 0.22, 0.05), brass, 0.0, root)
	_add_box(Vector3(0.0, 0.73, 0.17), Vector3(1.20, 0.05, 0.06), body_top, 0.0, root)
	# 拉杆天线：从机身左后角斜向左上伸出
	_add_cylinder(Vector3(-0.85, 0.92, -0.16), 0.010, 0.015, 0.95, silver, root, Vector3(0.0, 0.0, 0.42))
	_add_sphere(Vector3(-1.04, 1.36, -0.16), 0.022, silver, root)


func _build_calculator(base: Vector3, parent: Node3D, rot_y := 0.0) -> void:
	var root := _prop(base, rot_y, parent)
	_add_contact_shadow(root, 0.58, 0.74)
	var shell := _plain_mat(Color("#2c3136"), 0.50, 0.25)
	var bezel := _plain_mat(Color("#1c2023"), 0.55, 0.20)
	var lcd := _plain_mat(Color("#a9c29a"), 0.35)
	lcd.emission_enabled = true
	lcd.emission = Color("#93b184")
	lcd.emission_energy_multiplier = 0.28
	var ink := _plain_mat(Color("#243026"), 0.6)
	var key_gray := _plain_mat(Color("#8f9694"), 0.50, 0.10)
	var key_num := _plain_mat(Color("#cfd4c9"), 0.50, 0.05)
	var key_orange := _plain_mat(Color("#c8622a"), 0.55)
	var key_red := _plain_mat(Color("#a33a30"), 0.55)
	# 机身：1.0 宽 × 0.16 厚 × 1.34 长（-z 朝远处 = 计算器顶部）
	_add_box(Vector3(0.0, 0.08, 0.0), Vector3(1.0, 0.16, 1.34), shell, 0.0, root)
	# 液晶屏（上方）
	_add_box(Vector3(0.0, 0.165, -0.42), Vector3(0.78, 0.014, 0.36), bezel, 0.0, root)
	_add_box(Vector3(0.0, 0.173, -0.42), Vector3(0.68, 0.012, 0.27), lcd, 0.0, root)
	# 屏幕上的数字（“0.” 样式）
	_add_box(Vector3(0.20, 0.182, -0.42), Vector3(0.11, 0.004, 0.04), ink, 0.0, root)
	_add_box(Vector3(0.28, 0.182, -0.34), Vector3(0.035, 0.004, 0.035), ink, 0.0, root)
	# 按键 4 × 4：右下橙色“=”，右上红色“C”
	for row in range(4):
		for col in range(4):
			var bx := -0.33 + float(col) * 0.22
			var bz := 0.02 + float(row) * 0.165
			var km: Material = key_num if (col < 3 and row > 0) or (col == 0) else key_gray
			if col == 3 and row == 0:
				km = key_red
			elif col == 3 and row == 3:
				km = key_orange
			_add_box(Vector3(bx, 0.175, bz), Vector3(0.16, 0.035, 0.11), km, 0.0, root)


## 茶杯与茶碟：瓷碟 + 上宽下窄的瓷杯 + 液面 + 杯口色环 + 侧把手 + 茶匙。
func _build_teacup(base: Vector3, parent: Node3D, rot_y := 0.0, liquid := Color("#5a3418"), with_spoon := true) -> void:
	var root := _prop(base, rot_y, parent)
	_add_contact_shadow(root, 0.60, 0.60)
	var ceramic := _plain_mat(Color("#e3d9c2"), 0.22, 0.04)
	var band := _plain_mat(Color("#3f5c6b"), 0.30, 0.05)
	var gold := _gold_mat()
	var tea := _plain_mat(liquid, 0.15, 0.0)
	var silver := _plain_mat(Color("#b9b3a4"), 0.25, 0.70)
	# 茶碟 + 金圈
	_add_cylinder(Vector3(0.0, 0.024, 0.0), 0.46, 0.40, 0.048, ceramic, root)
	_add_ring(Vector3(0.0, 0.050, 0.0), 0.335, gold, 0.010, root)
	# 杯身（上宽下窄）+ 杯口蓝边 + 液面
	_add_cylinder(Vector3(0.0, 0.045 + 0.21, 0.0), 0.30, 0.21, 0.42, ceramic, root)
	_add_ring(Vector3(0.0, 0.045 + 0.405, 0.0), 0.292, band, 0.024, root)
	_add_cylinder(Vector3(0.0, 0.045 + 0.402, 0.0), 0.262, 0.262, 0.012, tea, root)
	# 把手：竖直圆环，朝 +x 伸出
	var handle := MeshInstance3D.new()
	var handle_mesh := TorusMesh.new()
	handle_mesh.inner_radius = 0.095
	handle_mesh.outer_radius = 0.165
	handle_mesh.rings = 24
	handle_mesh.ring_segments = 10
	handle.mesh = handle_mesh
	handle.material_override = ceramic
	handle.position = Vector3(0.285, 0.25, 0.0)
	handle.rotation.x = PI / 2.0
	root.add_child(handle)
	if with_spoon:
		_add_box(Vector3(-0.14, 0.062, 0.33), Vector3(0.32, 0.018, 0.05), silver, 0.55, root)
		var bowl := _add_sphere(Vector3(-0.27, 0.060, 0.44), 0.065, silver, root)
		bowl.scale = Vector3(1.0, 0.32, 0.75)


func _build_ashtray(base: Vector3, parent: Node3D, rot_y := 0.0) -> void:
	var root := _prop(base, rot_y, parent)
	_add_contact_shadow(root, 0.48, 0.48)
	var glass := _plain_mat(Color("#2f4a40"), 0.18, 0.15) # 墨绿玻璃烟灰缸
	var glass_hi := _plain_mat(Color("#4d6d5c"), 0.12, 0.20)
	var ash := _plain_mat(Color("#6b655c"), 0.95)
	var paper := _plain_mat(Color("#ece2cc"), 0.85)
	var filter := _plain_mat(Color("#c98b3f"), 0.80)
	var ember := _plain_mat(Color("#2c2622"), 0.95)
	_add_cylinder(Vector3(0.0, 0.07, 0.0), 0.42, 0.36, 0.14, glass, root)
	_add_cylinder(Vector3(0.0, 0.142, 0.0), 0.30, 0.30, 0.016, _plain_mat(Color("#1c2a24"), 0.5, 0.1), root)
	_add_ring(Vector3(0.0, 0.146, 0.0), 0.40, glass_hi, 0.036, root)
	_add_cylinder(Vector3(0.04, 0.153, 0.03), 0.14, 0.14, 0.010, ash, root)
	# 两根烟蒂：一根平放缸沿，一根斜搁
	_add_cylinder(Vector3(-0.06, 0.180, -0.17), 0.026, 0.026, 0.28, paper, root, Vector3(0.0, 0.0, PI / 2.0))
	_add_cylinder(Vector3(0.11, 0.180, -0.17), 0.028, 0.028, 0.09, filter, root, Vector3(0.0, 0.0, PI / 2.0))
	_add_cylinder(Vector3(-0.21, 0.180, -0.17), 0.024, 0.024, 0.03, ember, root, Vector3(0.0, 0.0, PI / 2.0))
	_add_cylinder(Vector3(0.10, 0.190, 0.13), 0.026, 0.026, 0.26, paper, root, Vector3(0.0, 0.55, PI / 2.0))
	_add_cylinder(Vector3(0.22, 0.190, 0.195), 0.028, 0.028, 0.07, filter, root, Vector3(0.0, 0.55, PI / 2.0))


## 破旧报纸：底层数张歪斜叠放，顶张印报头、三栏文字线、图块和咖啡渍圆环，一角翘起。
func _build_newspaper(base: Vector3, parent: Node3D, rot_y := 0.0, scale_f := 1.0, sheets := 3) -> void:
	var root := _prop(base, rot_y, parent)
	root.scale = Vector3(scale_f, 1.0, scale_f)
	var w := 1.28
	var d := 0.88
	_add_contact_shadow(root, w * 0.56, d * 0.58)
	var paper := _plain_mat(Color("#d8c7a0"), 0.95)
	var paper_dark := _plain_mat(Color("#b3a17c"), 0.96)
	var paper_light := _plain_mat(Color("#e7daba"), 0.92)
	var ink := _plain_mat(Color("#4b4237"), 0.90)
	var ink_faint := _plain_mat(Color("#97886d"), 0.92)
	var stain := _plain_mat(Color("#6d4a2c"), 0.95)
	var red := _plain_mat(Color("#9c3a2d"), 0.85)
	# 底层几张：一张比一张旧，逐层轻微错位旋转
	for i in range(sheets):
		var s := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(w - 0.05 * float(i), 0.018, d - 0.04 * float(i))
		s.mesh = sm
		s.material_override = paper_dark if i == 0 else (paper if i == sheets - 1 else paper_light)
		s.position = Vector3((float(i) - float(sheets - 1) * 0.5) * 0.05, 0.012 + float(i) * 0.018, (float(i) - float(sheets - 1) * 0.5) * 0.04)
		s.rotation.y = (float(i) - float(sheets - 1) * 0.5) * 0.07
		root.add_child(s)
	var top_y := 0.012 + float(sheets - 1) * 0.018 + 0.012
	# 报头横条 + 红色刊名块
	_add_box(Vector3(0.0, top_y, -d * 0.32), Vector3(w * 0.72, 0.006, 0.075), ink, 0.0, root)
	_add_box(Vector3(-w * 0.20, top_y + 0.002, -d * 0.32), Vector3(w * 0.20, 0.006, 0.050), red, 0.0, root)
	# 三栏文字线（中间栏顶部留出图块）
	for col in range(3):
		var cx := (float(col) - 1.0) * w * 0.30
		for line in range(7):
			if col == 1 and line < 3:
				continue
			var lz := -d * 0.14 + float(line) * 0.075
			var lw := w * 0.25 * (0.70 if (line % 3) == 2 else 1.0)
			_add_box(Vector3(cx - (w * 0.25 - lw) * 0.5, top_y, lz), Vector3(lw, 0.005, 0.022), ink_faint, 0.0, root)
	_add_box(Vector3(0.0, top_y, -d * 0.07), Vector3(w * 0.25, 0.006, 0.20), ink, 0.0, root)
	# 咖啡渍圆环
	_add_ring(Vector3(w * 0.24, top_y + 0.004, d * 0.20), 0.14, stain, 0.022, root)
	# 翘起的折角
	var corner := _add_box(Vector3(w * 0.40, top_y + 0.035, -d * 0.34), Vector3(0.18, 0.010, 0.14), paper_dark, 0.0, root)
	corner.rotation = Vector3(0.55, 0.5, 0.25)


func _build_cards(base: Vector3, parent: Node3D, rot_y := 0.0) -> void:
	var root := _prop(base, rot_y, parent)
	_add_contact_shadow(root, 0.38, 0.48)
	var paper := _plain_mat(Color("#e9e1cd"), 0.75)
	var back_red := _plain_mat(Color("#9c3229"), 0.65)
	var back_red_hi := _plain_mat(Color("#c0564a"), 0.60)
	var back_black := _plain_mat(Color("#2c3330"), 0.70)
	var gold := _gold_mat()
	# 底牌：红背朝上 + 金色内框
	_add_box(Vector3(-0.05, 0.016, 0.02), Vector3(0.46, 0.020, 0.66), back_red, 0.0, root)
	_add_box(Vector3(-0.05, 0.028, 0.02), Vector3(0.36, 0.006, 0.56), back_red_hi, 0.0, root)
	_add_box(Vector3(-0.05, 0.032, 0.02), Vector3(0.26, 0.006, 0.46), back_red, 0.0, root)
	# 顶牌：翻开的牌面 + 方块花色 + 角标
	_add_box(Vector3(0.06, 0.030, -0.02), Vector3(0.46, 0.020, 0.66), paper, 0.10, root)
	_add_box(Vector3(0.06, 0.044, -0.02), Vector3(0.13, 0.006, 0.13), back_black, 0.10 + PI / 4.0, root)
	_add_box(Vector3(0.06 - 0.17, 0.044, -0.02 - 0.25), Vector3(0.055, 0.006, 0.075), back_black, 0.10, root)
	_add_box(Vector3(0.06 + 0.17, 0.044, -0.02 + 0.25), Vector3(0.055, 0.006, 0.075), back_black, 0.10, root)
	_add_box(Vector3(0.06, 0.0445, -0.02), Vector3(0.07, 0.006, 0.07), gold, 0.10 + PI / 4.0, root)


func _build_matchbox(base: Vector3, parent: Node3D, rot_y := 0.0) -> void:
	var root := _prop(base, rot_y, parent)
	_add_contact_shadow(root, 0.32, 0.24)
	var inner := _plain_mat(Color("#c9a56b"), 0.85)
	var sleeve := _plain_mat(Color("#8f2f25"), 0.65)
	var label := _plain_mat(Color("#e2cf9e"), 0.80)
	var striker := _plain_mat(Color("#3a2b1e"), 0.95)
	_add_box(Vector3(0.0, 0.055, 0.0), Vector3(0.46, 0.11, 0.30), inner, 0.0, root)
	_add_box(Vector3(0.02, 0.060, 0.0), Vector3(0.34, 0.115, 0.305), sleeve, 0.0, root)
	_add_box(Vector3(0.02, 0.122, 0.0), Vector3(0.24, 0.008, 0.16), label, 0.0, root)
	_add_box(Vector3(-0.15, 0.060, 0.0), Vector3(0.10, 0.118, 0.305), striker, 0.0, root)


func _build_pen(base: Vector3, parent: Node3D, rot_y := 0.0) -> void:
	var root := _prop(base, rot_y, parent)
	_add_contact_shadow(root, 0.48, 0.10)
	var barrel := _plain_mat(Color("#314a60"), 0.30, 0.45)
	var gold := _gold_mat()
	# 笔身沿组内 X 轴摆放，笔尖朝 +x
	_add_cylinder(Vector3(0.0, 0.030, 0.0), 0.026, 0.030, 0.78, barrel, root, Vector3(0.0, 0.0, PI / 2.0))
	_add_cylinder(Vector3(0.43, 0.030, 0.0), 0.008, 0.026, 0.09, gold, root, Vector3(0.0, 0.0, -PI / 2.0))
	_add_cylinder(Vector3(-0.40, 0.034, 0.0), 0.012, 0.012, 0.10, gold, root, Vector3(0.0, 0.0, PI / 2.0))

# —— 桌面杂物：让这张桌子像主人公的窝 ——
# 全部按**屏幕坐标**反投影摆位（_screen_to_desk），所以改相机/桌深也不会漂到猪身上。
# 摆放原则：避开小猪活动区（x 270..1010）和 2D 钱堆那一排（y 168..258），
# 只占桌面左右两条空档；尺寸按该处「1 像素 = 多少世界单位」换算，屏幕上的大小始终一致。

func _surface_y() -> float:
	# 深色台面（felt）的上表面高度：杂物节点整体抬到这个高度，物件才不会陷进桌里
	return 0.0295 * _sc


func _world_per_px(screen: Vector2) -> float:
	return _screen_to_desk(screen).distance_to(_screen_to_desk(screen + Vector2(1.0, 0.0)))


func _at(screen: Vector2) -> Vector3:
	var p := _screen_to_desk(screen)
	p.y = 0.0 # 杂物节点已经抬到台面高度，这里只给桌面内的水平位置
	return p


func _build_clutter() -> void:
	var clutter := Node3D.new()
	clutter.name = "Clutter"
	# 相机俯角 62°，竖直方向在画面上会被压到 cos(俯角) ≈ 0.47 倍：
	# 杂物节点整体在 y 上拉伸 1/cos 补回来，酒瓶/泡面桶才不会被压成矮罐子和扁饼。
	# 节点内所有物件都按"底部贴着 y=0"来建，拉伸后仍然稳稳立在台面上。
	clutter.scale = Vector3(1.0, 1.0 / cos(_pitch), 1.0)
	clutter.position = Vector3(0.0, _surface_y(), 0.0)
	add_child(clutter)
	# 右侧：烟灰缸（主角道具）+ 散落的烟头 + 两个空酒瓶 + 泡面桶
	var ember := _build_clutter_ashtray(Vector2(1105.0, 445.0), clutter)
	_clutter_anchors["ember"] = clutter.position + Vector3(
		ember.x * clutter.scale.x, ember.y * clutter.scale.y, ember.z * clutter.scale.z)
	_add_butt_px(Vector2(1048.0, 398.0), 1.25, 32.0, clutter)
	_add_butt_px(Vector2(1140.0, 530.0), -0.55, 30.0, clutter)
	_add_butt_px(Vector2(1062.0, 500.0), 2.35, 28.0, clutter)
	_build_bottle(Vector2(1160.0, 344.0), clutter, Color("#2e5a3b"), -0.45, true)
	_build_bottle(Vector2(1068.0, 332.0), clutter, Color("#6a4a22"), 0.32, true)
	_build_noodle_cup(Vector2(1118.0, 578.0), clutter, -0.55, true)
	# 左侧：揉成团的废纸 + 捏扁的易拉罐 + 两张刮刮乐 + 一个烟头
	_add_paper_ball(Vector2(126.0, 352.0), 17.0, 1.0, clutter)
	_add_paper_ball(Vector2(182.0, 432.0), 14.0, 2.6, clutter)
	_add_paper_ball(Vector2(116.0, 502.0), 15.0, 4.1, clutter)
	_build_can(Vector2(186.0, 572.0), clutter, 0.5, Color("#9c3a2e"))
	_build_ticket(Vector2(198.0, 352.0), clutter, -0.22)
	_build_ticket(Vector2(240.0, 378.0), clutter, 0.34)
	_add_butt_px(Vector2(214.0, 476.0), 0.9, 30.0, clutter)


## 烟灰缸：深色缸体 + 金属缸沿 + 一层烟灰，缸里横七竖八压着四个烟头，
## 缸沿上还架着一支没掐灭的（烟头朝外），返回它的烟头世界坐标给主场景画烟。
func _build_clutter_ashtray(screen: Vector2, parent: Node3D) -> Vector3:
	var base := _at(screen)
	var s := _world_per_px(screen)
	var r := 40.0 * s
	var h := r * 0.26
	var body := _plain_mat(Color("#2b3035"), 0.2, 0.25)
	var rim := _plain_mat(Color("#8b929a"), 0.24, 0.65)
	var ash := _plain_mat(Color("#57534d"), 0.95)
	_add_cylinder(base + Vector3(0.0, h * 0.5, 0.0), r, r * 0.90, h, body, parent)
	# 缸沿用一圈平顶金属盘做（比圆环更像真的缸沿：圆环被竖直拉伸后会变成一圈细铁丝）
	_add_cylinder(base + Vector3(0.0, h + 0.002, 0.0), r, r, 0.004, rim, parent)
	_add_cylinder(base + Vector3(0.0, h + 0.006, 0.0), r * 0.78, r * 0.78, 0.004, ash, parent)
	var butt_y := h + 0.008 + 2.8 * s
	_add_butt(base + Vector3(-r * 0.30, butt_y, -r * 0.22), 0.70, 32.0 * s, 2.8 * s, parent)
	_add_butt(base + Vector3(r * 0.24, butt_y, r * 0.30), -1.10, 29.0 * s, 2.8 * s, parent)
	_add_butt(base + Vector3(r * 0.06, butt_y, -r * 0.42), 2.20, 27.0 * s, 2.8 * s, parent)
	_add_butt(base + Vector3(-r * 0.44, butt_y, r * 0.32), -0.30, 30.0 * s, 2.8 * s, parent)
	# 架在缸沿上、还燃着的那支：过滤嘴压在缸里，烟头伸到缸外
	var rest := base + Vector3(r * 0.56, h + 0.008 + 3.0 * s, -r * 0.10)
	_add_butt(rest, 0.0, 58.0 * s, 3.0 * s, parent, true)
	return rest + Vector3(58.0 * s * 0.45, 0.0, 0.0)


## 一截烟头：橙色过滤嘴 + 白纸卷，lit=true 时带一截发红的烟灰
func _add_butt(pos: Vector3, yaw: float, length: float, radius: float, parent: Node3D, lit := false) -> void:
	var paper := _plain_mat(Color("#e6dfcf"), 0.85)
	var filter := _plain_mat(Color("#c58a45"), 0.8)
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	_add_cylinder(Vector3(-length * 0.31, 0.0, 0.0), radius, radius, length * 0.38, filter, root, Vector3(0.0, 0.0, PI / 2.0))
	_add_cylinder(Vector3(length * 0.11, 0.0, 0.0), radius, radius, length * 0.62, paper, root, Vector3(0.0, 0.0, PI / 2.0))
	if lit:
		var ember := _plain_mat(Color("#ff7a2e"), 0.7)
		ember.emission_enabled = true
		ember.emission = Color("#ff5a1a")
		ember.emission_energy_multiplier = 2.4
		_add_cylinder(Vector3(length * 0.45, 0.0, 0.0), radius * 1.06, radius * 1.06, length * 0.10, ember, root, Vector3(0.0, 0.0, PI / 2.0))


func _add_butt_px(screen: Vector2, yaw: float, length_px: float, parent: Node3D) -> void:
	var s := _world_per_px(screen)
	_add_butt(_at(screen) + Vector3(0.0, 2.8 * s, 0.0), yaw, length_px * s, 2.8 * s, parent)


## 空酒瓶：瓶身 + 瓶肩 + 瓶颈 + 瓶盖 + 一圈酒标；lying=true 时倒伏在桌上
func _build_bottle(screen: Vector2, parent: Node3D, tint: Color, yaw: float, lying: bool) -> void:
	var base := _at(screen)
	var s := _world_per_px(screen)
	var body_r := 12.0 * s
	var body_h := 46.0 * s
	var neck_r := 4.6 * s
	var neck_h := 24.0 * s
	var total := body_h + neck_h
	var glass := _plain_mat(tint, 0.16, 0.2)
	var label := _plain_mat(Color("#d6c9a4"), 0.8)
	var cap := _plain_mat(Color("#b7a06a"), 0.35, 0.6)
	var root := Node3D.new()
	parent.add_child(root)
	var holder := Node3D.new() # 瓶子几何从底到顶建在 0..total，再整体下移半个瓶高，绕中心转
	holder.position = Vector3(0.0, -total * 0.5, 0.0)
	root.add_child(holder)
	_add_cylinder(Vector3(0.0, body_h * 0.5, 0.0), body_r, body_r, body_h, glass, holder)
	_add_cylinder(Vector3(0.0, body_h + neck_h * 0.20, 0.0), neck_r, body_r, neck_h * 0.40, glass, holder)
	_add_cylinder(Vector3(0.0, body_h + neck_h * 0.65, 0.0), neck_r, neck_r, neck_h * 0.50, glass, holder)
	_add_cylinder(Vector3(0.0, body_h + neck_h * 0.95, 0.0), neck_r * 1.15, neck_r * 1.15, neck_h * 0.10, cap, holder)
	_add_cylinder(Vector3(0.0, body_h * 0.42, 0.0), body_r * 1.03, body_r * 1.03, body_h * 0.36, label, holder)
	if lying:
		root.rotation = Vector3(0.0, yaw, PI / 2.0)
		root.position = base + Vector3(0.0, body_r, 0.0)
	else:
		root.rotation.y = yaw
		root.position = base + Vector3(0.0, total * 0.5, 0.0)


## 泡面桶：纸桶 + 红色腰封 + 桶里残留的面汤；lying=true 时侧翻在桌上，叉子掉在一边。
## （不立着放：相机俯角大、物件又靠画面边缘，竖直的东西在画面上会外倾四十多度，像要倒下。）
func _build_noodle_cup(screen: Vector2, parent: Node3D, yaw: float, lying: bool) -> void:
	var base := _at(screen)
	var s := _world_per_px(screen)
	var top_r := 21.0 * s
	var bot_r := 15.0 * s
	var h := 38.0 * s
	var cup := _plain_mat(Color("#e4ded0"), 0.62)
	var band := _plain_mat(Color("#b3382c"), 0.6)
	var soup := _plain_mat(Color("#8a6a35"), 0.4)
	var fork := _plain_mat(Color("#e8e6e0"), 0.3, 0.2)
	var root := Node3D.new()
	parent.add_child(root)
	var holder := Node3D.new()
	holder.position = Vector3(0.0, -h * 0.5, 0.0)
	root.add_child(holder)
	_add_cylinder(Vector3(0.0, h * 0.5, 0.0), top_r, bot_r, h, cup, holder)
	# 腰封贴着桶身锥度走，不然会像套了个大环
	var band_top := bot_r + (top_r - bot_r) * 0.70
	var band_bot := bot_r + (top_r - bot_r) * 0.40
	_add_cylinder(Vector3(0.0, h * 0.55, 0.0), band_top * 1.02, band_bot * 1.02, h * 0.30, band, holder)
	_add_cylinder(Vector3(0.0, h * 0.99, 0.0), top_r * 0.90, top_r * 0.90, 0.006, soup, holder)
	if lying:
		root.rotation = Vector3(0.0, yaw, PI / 2.0)
		root.position = base + Vector3(0.0, (top_r + bot_r) * 0.46, 0.0)
		# 叉子平躺在旁边
		_add_cylinder(base + Vector3(top_r * 1.5, 2.2 * s, top_r * 0.9), 2.0 * s, 2.0 * s, 46.0 * s, fork, parent, Vector3(0.0, yaw + 0.9, PI / 2.0))
	else:
		root.rotation.y = yaw
		root.position = base + Vector3(0.0, h * 0.5, 0.0)


## 揉成团的废纸：低面数球 + 每个顶点随机抖动 + 每面独立法线（平直着色），
## 才有纸被揉皱后那种"一块亮一块暗"的棱角；用光滑球看起来像一颗鸡蛋。
func _add_paper_ball(screen: Vector2, radius_px: float, seed: float, parent: Node3D) -> void:
	var base := _at(screen)
	var s := _world_per_px(screen)
	var r := radius_px * s
	var mat := _plain_mat(Color("#d9d2c2"), 0.92)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # 手搓网格的绕序不一定对，双面渲染兜底
	const RINGS := 4
	const SEGS := 6
	var pts: Array[Vector3] = []
	for ring in range(RINGS + 1):
		var phi := PI * float(ring) / float(RINGS)
		for seg in range(SEGS):
			var theta := TAU * float(seg) / float(SEGS) + (PI / float(SEGS) if ring % 2 == 1 else 0.0)
			var jitter := 0.74 + 0.52 * absf(sin(seed * 12.9898 + float(ring * SEGS + seg) * 78.233))
			pts.append(Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta)) * r * jitter)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(RINGS):
		for seg in range(SEGS):
			var a := pts[ring * SEGS + seg]
			var b := pts[ring * SEGS + (seg + 1) % SEGS]
			var c := pts[(ring + 1) * SEGS + seg]
			var d := pts[(ring + 1) * SEGS + (seg + 1) % SEGS]
			_add_flat_tri(st, a, c, b)
			_add_flat_tri(st, b, c, d)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	node.position = base + Vector3(0.0, r * 0.72, 0.0)
	node.rotation = Vector3(seed * 0.4, seed * 1.9, seed * 0.3)
	parent.add_child(node)


## 往 SurfaceTool 里加一个平直着色的三角形：三个顶点各写一遍同一个面法线
func _add_flat_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.0000001:
		return
	n = n.normalized()
	if n.dot(a + b + c) < 0.0: # 法线朝里就翻过来，保证每面都朝外受光
		n = -n
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)


## 捏扁后倒伏的易拉罐
func _build_can(screen: Vector2, parent: Node3D, yaw: float, tint: Color) -> void:
	var base := _at(screen)
	var s := _world_per_px(screen)
	var r := 11.0 * s
	var h := 38.0 * s
	var body := _plain_mat(tint, 0.3, 0.45)
	var metal := _plain_mat(Color("#b9bcc0"), 0.28, 0.7)
	var root := Node3D.new()
	root.position = base + Vector3(0.0, r * 0.76, 0.0)
	root.rotation = Vector3(0.0, yaw, PI / 2.0)
	root.scale = Vector3(0.74, 1.0, 1.0) # 沿世界竖直方向压扁：罐身被捏过
	parent.add_child(root)
	_add_cylinder(Vector3.ZERO, r, r, h, body, root)
	_add_cylinder(Vector3(0.0, h * 0.5, 0.0), r * 1.02, r * 1.02, h * 0.08, metal, root)
	_add_cylinder(Vector3(0.0, -h * 0.5, 0.0), r * 1.02, r * 1.02, h * 0.08, metal, root)


## 一张刮刮乐：米色票面 + 票头一道红条 + 一块刮开的银灰涂层
func _build_ticket(screen: Vector2, parent: Node3D, yaw: float) -> void:
	var base := _at(screen)
	var s := _world_per_px(screen)
	var w := 48.0 * s
	var d := 28.0 * s
	_add_box(base + Vector3(0.0, 0.004, 0.0), Vector3(w, 0.006, d), _plain_mat(Color("#d9cfae"), 0.85), yaw, parent)
	var off := w * 0.12
	_add_box(base + Vector3(off * cos(yaw), 0.008, -off * sin(yaw)), Vector3(w * 0.62, 0.004, d * 0.5),
		_plain_mat(Color("#8d9299"), 0.35, 0.55), yaw, parent)
	var head := -d * 0.32
	_add_box(base + Vector3(head * sin(yaw), 0.008, head * cos(yaw)), Vector3(w * 0.92, 0.004, d * 0.16),
		_plain_mat(Color("#b3382c"), 0.7), yaw, parent)


## 杂物锚点在游戏画面里的位置（主场景拿它画烟）
func clutter_anchor_screen(anchor: String) -> Vector2:
	if _cam == null or not _clutter_anchors.has(anchor):
		return Vector2.INF
	return _cam.unproject_position(_clutter_anchors[anchor])

# 将逻辑画布上的瞄准点沿桌面相机射线投到指定高度。
func at_height(pixel: Vector2, height: float) -> Vector3:
	var eye := _cam.project_ray_origin(pixel)
	var ray := _cam.project_ray_normal(pixel)
	return eye + ray * ((height - eye.y) / ray.y)

var _loose_coins: Array[MeshInstance3D] = []
var _coin_cursor := 0
var _coin_materials: Dictionary = {}

func begin_coin_frame() -> void:
	for i in range(_coin_cursor):
		_loose_coins[i].hide()
	_coin_cursor = 0


func show_loose_coin(pixel: Vector2, lift: float, radius: float, spin: float,
		flat: float, gold: bool, back: bool, opacity := 1.0, yaw := 0.0) -> void:
	if _coin_cursor == _loose_coins.size():
		var coin := MeshInstance3D.new()
		if _loose_coins.is_empty():
			var model := preload("res://assets/models/coin_silver.glb").instantiate()
			var source := model as MeshInstance3D
			if source == null:
				source = model.find_children("*", "MeshInstance3D", true)[0]
			coin.mesh = source.mesh
			model.free()
			for is_gold in [false, true]:
				var metal := coin.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
				metal.albedo_color = Color("#ffcb67") if is_gold else Color.WHITE
				metal.metallic = 0.28
				metal.roughness = 0.38
				_coin_materials[is_gold] = metal
		else:
			coin.mesh = _loose_coins[0].mesh
		add_child(coin)
		_loose_coins.append(coin)
	var instance := _loose_coins[_coin_cursor]
	_coin_cursor += 1
	instance.material_override = _coin_materials[gold]
	var tilt := spin * (1.0 - flat)
	var rotation_basis := Basis(Vector3.UP, yaw + spin * 0.43) * Basis(Vector3.RIGHT, tilt + (PI / 2 if back else -PI / 2))
	var size := radius / 90.0 * smoothstep(0.0, 0.65, opacity)
	# 边缘接触桌面时，币心高度由倾角和实际半厚度共同决定。
	var clearance := size * (absf(sin(tilt)) + 0.157 * absf(cos(tilt)))
	var center := at_height(pixel, _surface_y() + lift / 90.0) + Vector3.UP * clearance
	instance.transform = Transform3D(rotation_basis.scaled(Vector3.ONE * size), center)
	instance.show()


func set_shuffle_camera(enabled: bool) -> void:
	var angle := minf(_pitch, deg_to_rad(38.0)) if enabled else _pitch
	var dist := dist_override if dist_override > 0.0 else CAM_DIST
	_cam.look_at_from_position(Vector3(0.0, dist * sin(angle), dist * cos(angle)), Vector3.ZERO)
	_cam.force_update_transform()

func build_shuffle_coins(slots: Array, row_y: float) -> Node3D:
	var display := Node3D.new()
	display.name = "ShuffleCoins"
	add_child(display)
	var scene := preload("res://assets/models/coin_silver.glb")
	var model := scene.instantiate()
	var source := model as MeshInstance3D
	if source == null:
		source = model.find_children("*", "MeshInstance3D", true)[0] as MeshInstance3D
	var bounds := source.get_aabb()
	var coin_scale := 0.38 / maxf(bounds.size.x, bounds.size.y)
	var coin_pose := Basis(Vector3.RIGHT, -PI / 2.0).scaled(Vector3.ONE * coin_scale)
	var thickness := bounds.size.z * coin_scale
	var center_offset := coin_pose * bounds.get_center()
	var coins := MultiMesh.new()
	coins.transform_format = MultiMesh.TRANSFORM_3D
	var coin_mesh := source.mesh.duplicate() as ArrayMesh
	for surface in range(coin_mesh.get_surface_count()):
		var original := coin_mesh.surface_get_material(surface) as StandardMaterial3D
		if original != null:
			var gold := original.duplicate() as StandardMaterial3D
			gold.albedo_color = Color(1.0, 0.85, 0.50)
			gold.metallic = 0.28
			gold.roughness = 0.38
			gold.metallic_specular = 0.52
			coin_mesh.surface_set_material(surface, gold)
	coins.mesh = coin_mesh
	model.free()
	var transforms: Array[Transform3D] = []
	for slot: Vector2 in slots:
		for row in range(2):
			for col in range(4):
				var pixel := Vector2(slot.x + (float(col) - 1.5) * 32.0, row_y - float(row) * 32.0)
				var base := at_height(pixel, _surface_y() + thickness * 0.5)
				var height := 9 if row == 0 else 17
				for layer in range(height):
					var offset := Vector3.UP * float(layer) * thickness
					transforms.append(Transform3D(coin_pose, base + offset - center_offset))
	coins.instance_count = transforms.size()
	for i in range(transforms.size()):
		coins.set_instance_transform(i, transforms[i])
	var mesh := MultiMeshInstance3D.new()
	mesh.multimesh = coins
	display.add_child(mesh)
	# 贴桌投影：每摞金币在桌面右下投出一片柔影（同步台灯方向），让硬币落在桌面上而不是悬空
	var shadow_plane := PlaneMesh.new()
	shadow_plane.size = Vector2(2.0, 2.0) # PlaneMesh 自带 XZ 平面、法线 +Y，直接贴桌
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.albedo_color = Color(0.02, 0.014, 0.008, 0.38)
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow_plane.material = shadow_mat
	var shadows := MultiMesh.new()
	shadows.transform_format = MultiMesh.TRANSFORM_3D
	shadows.mesh = shadow_plane
	var shadow_transforms: Array[Transform3D] = []
	for slot: Vector2 in slots:
		for row in range(2):
			for col in range(4):
				var pixel := Vector2(slot.x + (float(col) - 1.5) * 32.0, row_y - float(row) * 32.0)
				var ground := at_height(pixel + Vector2(7.0, 10.0), _surface_y() + 0.006)
				var basis := Basis().scaled(Vector3(0.24, 1.0, 0.17))
				shadow_transforms.append(Transform3D(basis, ground))
	shadows.instance_count = shadow_transforms.size()
	for i in range(shadow_transforms.size()):
		shadows.set_instance_transform(i, shadow_transforms[i])
	var shadow_mesh := MultiMeshInstance3D.new()
	shadow_mesh.multimesh = shadows
	display.add_child(shadow_mesh)
	return display
