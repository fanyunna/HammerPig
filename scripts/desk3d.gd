extends SubViewport
class_name Desk3D

## 3D 赌场赌桌（背景）：全屏 SubViewport，main.gd 在 _draw() 最底层贴它的纹理。
##
## 用**透视**相机（不是正交）：有纵深收敛，看起来是"远处的桌子"，桌腿和地板也进画面。
## 透视下屏幕↔世界的换算不是线性的，用 _screen_to_desk()（project_ray_origin/normal
## 与桌面平面 y=0 求交）把屏幕像素反投影成桌面世界坐标，桌板就照它算尺寸：
## 桌板 = 猪活动区（PIG_BOUNDS）外扩一圈，所以猪始终站在桌上，不会跑出桌沿。
## 桌子是静止的，渲染模式 UPDATE_ONCE（只画一帧）。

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


func _add_box(pos: Vector3, size: Vector3, mat: Material, rot_y := 0.0, parent: Node3D = null) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation.y = rot_y
	(parent if parent != null else self).add_child(node)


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


func _add_chip_stack(x: float, z: float, count: int, mats: Array[Material], parent: Node3D = null) -> void:
	for i in range(count):
		var y := 0.045 + float(i) * 0.045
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


## 桌面账单堆中心在游戏画面中的位置，供主场景绘制点击提示和接收点击。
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
	key.light_energy = 0.98
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.position = Vector3(-5.0, 3.0, -3.0)
	fill.look_at_from_position(fill.position, Vector3.ZERO)
	fill.light_color = Color("#d4b18b")
	fill.light_energy = 0.28
	add_child(fill)
	var room_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8d7155")
	environment.ambient_light_energy = 0.27
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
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


## 赌桌的桌面装饰：沿桌沿一圈金色细线、中央两圈下注环、四角筹码堆、散落的几张牌。
## 全部摆在 y≈0.014 的桌面上，压得很薄，猪走过去不会被穿模。
func _decorate(frame: Dictionary, _sc := 1.0) -> void:
	# 按小猪活动区内沿摆放，物件尺寸收至原来的约七成。
	var decor := Node3D.new()
	decor.scale = Vector3(0.72, 0.72, 0.72)
	# 缩小道具同时补偿中心偏移，保证仍落在桌面中心附近。
	decor.position.z = frame.cz * 0.28
	add_child(decor)
	# 父节点缩放会一起压缩坐标；这里反向补偿位置，让物件仍分布在活动区四周。
	var w: float = frame.w / 0.72
	var d: float = frame.d / 0.72
	var cz: float = frame.cz
	var y := 0.018
	var far_z := cz - d / 2.0 + 0.55
	var paper_mat := _plain_mat(Color("#e8ddc4"), 0.88)
	var paper_shadow := _plain_mat(Color("#a58c67"), 0.9)
	var gold_mat := _gold_mat()
	# 赌桌识别度放到桌沿：中央不再铺下注圈和槽位。
	for i in range(4):
		var edge_x := lerpf(-w * 0.34, w * 0.34, float(i) / 3.0)
		_add_ring(Vector3(edge_x, y + 0.020, cz - d / 2.0 + 0.30), 0.095, gold_mat, 0.006, decor)
	# 桌角散叠的催缴单，顶纸印一道项目红线。
	for i in range(3):
		var sheet := MeshInstance3D.new()
		var sheet_mesh := BoxMesh.new()
		sheet_mesh.size = Vector3(0.82, 0.018, 0.56)
		sheet.mesh = sheet_mesh
		sheet.material_override = paper_shadow if i == 0 else paper_mat
		sheet.position = Vector3(-w / 2.0 + 0.72 + float(i) * 0.08, y + float(i) * 0.02, far_z + float(i) * 0.06)
		sheet.rotation.y = -0.12 + float(i) * 0.10
		decor.add_child(sheet)
	_bill_anchor = decor.to_global(Vector3(-w / 2.0 + 0.80, y + 0.075, far_z + 0.12))
	_add_box(Vector3(-w / 2.0 + 0.72, y + 0.067, far_z + 0.02), Vector3(0.55, 0.008, 0.045), _plain_mat(Color("#b84d3a"), 0.8), -0.12, decor)
	# 金币与筹码混放，暗示玩家刚押下去的一笔钱。
	var coin_mat := _gold_mat()
	for i in range(4):
		_add_disc(Vector3(w / 2.0 - 0.72 + float(i % 2) * 0.13, y + 0.025 + float(i / 2) * 0.035, far_z + 0.54 + float(i / 2) * 0.10), 0.095, 0.035, coin_mat, decor)
	var chip_mats: Array[Material] = [
		_plain_mat(Color("#a63832"), 0.45),
		_plain_mat(Color("#233e70"), 0.45),
		_plain_mat(Color("#262624"), 0.5),
	]
	_add_chip_stack(w / 2.0 - 0.62, far_z + 1.00, 5, chip_mats, decor)
	_add_chip_stack(w / 2.0 - 1.02, far_z + 1.28, 3, chip_mats, decor)
	# 两张斜放的扑克牌：暖白牌面配红/黑背纹，强化赌场桌的识别度。
	var card_red := _plain_mat(Color("#a83b32"), 0.6)
	var card_black := _plain_mat(Color("#26302d"), 0.7)
	var card_x := w / 2.0 - 1.55
	var card_z := far_z + 0.92
	_add_box(Vector3(card_x - 0.12, y + 0.027, card_z), Vector3(0.44, 0.018, 0.66), card_red, -0.18, decor)
	_add_box(Vector3(card_x + 0.17, y + 0.038, card_z + 0.05), Vector3(0.44, 0.018, 0.66), paper_mat, 0.12, decor)
	_add_box(Vector3(card_x + 0.17, y + 0.050, card_z + 0.05), Vector3(0.20, 0.006, 0.24), card_black, 0.12, decor)
	# 桌面道具贴边摆放，中央的猪活动区保持畅通。
	_build_desk_lamp(Vector3(-w / 2.0 + 0.78, y, far_z + 0.82), decor, 1.0)
	_build_radio(Vector3(w / 2.0 - 0.78, y, far_z + 0.42), decor)
	_build_calculator(Vector3(-w / 2.0 + 0.63, y, cz + d / 2.0 - 0.62), decor)
	_build_mug(Vector3(w / 2.0 - 0.62, y, cz + d / 2.0 - 0.62), decor)
	_build_pen(Vector3(w / 2.0 - 1.45, y + 0.035, cz + d / 2.0 - 0.40), decor)


func _build_desk_lamp(base: Vector3, parent: Node3D, scale_factor: float) -> void:
	var dark_metal := _plain_mat(Color("#202126"), 0.32, 0.72)
	var metal_edge := _plain_mat(Color("#554936"), 0.28, 0.68)
	var shade_mat := _plain_mat(Color("#17191d"), 0.45, 0.35)
	var bulb_mat := _plain_mat(Color("#ffdf9c"), 0.2, 0.0)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color("#ffbd63")
	bulb_mat.emission_energy_multiplier = 1.3
	_add_cylinder(base + Vector3(0.0, 0.045, 0.0), 0.26, 0.29, 0.09, dark_metal, parent)
	_add_cylinder(base + Vector3(0.0, 0.43, 0.0), 0.045, 0.05, 0.70, metal_edge, parent, Vector3(0.0, 0.0, -0.12))
	_add_sphere(base + Vector3(0.0, 0.78, -0.08), 0.085, dark_metal, parent)
	_add_cylinder(base + Vector3(0.0, 0.91, -0.10), 0.13, 0.34, 0.27, shade_mat, parent, Vector3(0.0, 0.0, -0.18))
	_add_sphere(base + Vector3(0.0, 0.75, -0.12), 0.095, bulb_mat, parent)
	var lamp_light := SpotLight3D.new()
	lamp_light.name = "WarmDeskLamp"
	lamp_light.light_color = Color("#ffd09a")
	lamp_light.light_energy = 2.4
	lamp_light.spot_range = 4.8 * scale_factor
	lamp_light.spot_angle = 58.0
	lamp_light.shadow_enabled = false
	lamp_light.position = base + Vector3(0.0, 0.76, -0.12)
	lamp_light.rotation.x = -1.05 # 灯光朝桌面中央下压
	parent.add_child(lamp_light)


func _build_radio(base: Vector3, parent: Node3D) -> void:
	var body := _plain_mat(Color("#292624"), 0.62, 0.12)
	var face := _plain_mat(Color("#17191b"), 0.8)
	var grille := _plain_mat(Color("#6b6255"), 0.9)
	var dial := _plain_mat(Color("#b08b55"), 0.3, 0.55)
	_add_box(base + Vector3(0.0, 0.20, 0.0), Vector3(0.88, 0.38, 0.58), body, -0.10, parent)
	_add_box(base + Vector3(-0.10, 0.397, 0.0), Vector3(0.48, 0.018, 0.40), face, -0.10, parent)
	for row in range(5):
		for col in range(7):
			var dot_x := -0.29 + float(col) * 0.064
			var dot_z := -0.14 + float(row) * 0.068
			_add_sphere(base + Vector3(dot_x, 0.412, dot_z), 0.018, grille, parent)
	_add_cylinder(base + Vector3(0.27, 0.414, -0.10), 0.07, 0.07, 0.035, dial, parent)
	_add_cylinder(base + Vector3(0.27, 0.414, 0.08), 0.045, 0.045, 0.035, face, parent)
	_add_box(base + Vector3(0.02, 0.414, 0.235), Vector3(0.70, 0.014, 0.025), grille, -0.10, parent)


func _build_calculator(base: Vector3, parent: Node3D) -> void:
	var shell := _plain_mat(Color("#24282c"), 0.58, 0.18)
	var screen := _plain_mat(Color("#8eaa8b"), 0.5)
	var button_mat := _plain_mat(Color("#8d9290"), 0.55, 0.12)
	_add_box(base + Vector3(0.0, 0.075, 0.0), Vector3(0.68, 0.13, 0.86), shell, 0.08, parent)
	_add_box(base + Vector3(0.0, 0.147, -0.25), Vector3(0.50, 0.012, 0.17), screen, 0.08, parent)
	for row in range(4):
		for col in range(4):
			var bx := -0.22 + float(col) * 0.145
			var bz := -0.03 + float(row) * 0.14
			_add_box(base + Vector3(bx, 0.151, bz), Vector3(0.09, 0.022, 0.075), button_mat, 0.08, parent)


func _build_mug(base: Vector3, parent: Node3D) -> void:
	var ceramic := _plain_mat(Color("#d8d0bd"), 0.24, 0.05)
	var coffee := _plain_mat(Color("#332117"), 0.22, 0.0)
	_add_cylinder(base + Vector3(0.0, 0.15, 0.0), 0.17, 0.19, 0.30, ceramic, parent)
	_add_cylinder(base + Vector3(0.0, 0.306, 0.0), 0.135, 0.135, 0.012, coffee, parent)
	var handle := MeshInstance3D.new()
	var handle_mesh := TorusMesh.new()
	handle_mesh.inner_radius = 0.075
	handle_mesh.outer_radius = 0.12
	handle_mesh.rings = 24
	handle_mesh.ring_segments = 8
	handle.mesh = handle_mesh
	handle.material_override = ceramic
	handle.position = base + Vector3(0.205, 0.16, 0.0)
	parent.add_child(handle)


func _build_pen(base: Vector3, parent: Node3D) -> void:
	var barrel := _plain_mat(Color("#314a60"), 0.28, 0.45)
	var clip := _plain_mat(Color("#c7a451"), 0.25, 0.75)
	_add_cylinder(base, 0.025, 0.025, 0.72, barrel, parent, Vector3(0.20, 0.0, 1.02))
	_add_cylinder(base + Vector3(0.31, 0.005, 0.16), 0.012, 0.026, 0.10, clip, parent, Vector3(0.20, 0.0, 1.02))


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
	var ember := _build_ashtray(Vector2(1105.0, 445.0), clutter)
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
	_build_ticket(Vector2(152.0, 300.0), clutter, -0.22)
	_build_ticket(Vector2(196.0, 326.0), clutter, 0.34)
	_add_butt_px(Vector2(214.0, 476.0), 0.9, 30.0, clutter)


## 烟灰缸：深色缸体 + 金属缸沿 + 一层烟灰，缸里横七竖八压着四个烟头，
## 缸沿上还架着一支没掐灭的（烟头朝外），返回它的烟头世界坐标给主场景画烟。
func _build_ashtray(screen: Vector2, parent: Node3D) -> Vector3:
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
