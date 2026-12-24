extends SubViewport
class_name Hammer3D

## 第一人称光标锤：单独的透明 3D 视口，随鼠标绘制，局部旋转交给 main.gd。
const VIEW_SIZE := 512
const OBJ_PATH := "res://models/hammer.obj"
static var use_obj := false # 实验开关：true 时用 OBJ 网格替换程序化酒桶锤（默认关，不影响游戏）
const GLB_HAND_PATH := "res://assets/models/hand_grip_game.glb"
static var use_glb_hand := true # 使用可随锤子整体变换的握棍手模型
static var glb_hand_roll := 0.0 # 掌心朝向俯视镜头，确保手指围住锤柄而不是被手背遮住
# 锤子+拳头一体资产（藏青羊角锤 + 珊瑚色握拳，烘焙 AO 贴图），优先于程序化拼装
const GRIP_ASSET := "res://assets/models/hammer_grip.glb"
static var use_grip_asset := true
static var grip_scale := 0.72
static var grip_yaw_deg := -25.0 # 头在右上、臂伸左下，对齐原作构图
static var grip_pitch_deg := -20.0 # 第一人称俯视：手背朝上从右下伸进来握锤；砸击由 main.gd 驱动 yaw 完成挥砸
static var grip_roll_deg := 0.0 # 屏面内绕纵轴的旋转：砸击末端把圆打击面转到贴桌朝向

## 背包里装备不同锤子时切换的「手 + 锤」一体模型（与 hammer_grip.glb 同一套朝向/尺度约定）
const GOLDEN_ALBEDO := Color(0.85, 0.65, 0.3)
const GOLDEN_METALLIC := 0.3
const GOLDEN_ROUGHNESS := 0.4
const GOLDEN_HAND_MAX_Y := 0.12 # 黄金锤是单个白模网格：局部 Y 低于此值的部分是手，保留肤色
const HAND_SKIN := Color("#e89a73") # 手皮肤色（与默认握锤手一致）
## 换装手锤统一回默认手：先按局部 Y 把换装模型的手恢复成默认肤色，再叠一层默认手网格盖住高模锯齿缝；
## 锤头/柄仍用新锤自己的网格与贴图（黄金锤白模用金色 + 手在 y < 0.12 分界）。
const HAND_OVERLAY_OFFSET := 0.03
const SWAP_HAND_SHADER_CODE := """
shader_type spatial;
uniform vec3 hand_color : source_color = vec3(0.963, 0.721, 0.645);
uniform float hand_max_y = 0.25;
uniform float hand_blend = 0.02;
uniform vec3 tool_color : source_color = vec3(1.0, 1.0, 1.0);
uniform sampler2D tool_tex;
uniform float use_tool_tex = 0.0;
uniform float tool_metallic = 0.0;
uniform float tool_roughness = 0.62;
uniform float hand_roughness = 0.62;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	float mask = smoothstep(hand_max_y - hand_blend, hand_max_y + hand_blend, local_pos.y);
	vec3 tcol = tool_color;
	if (use_tool_tex > 0.5) {
		tcol *= texture(tool_tex, UV).rgb;
	}
	ALBEDO = mix(hand_color, tcol, mask);
	METALLIC = mix(0.0, tool_metallic, mask);
	ROUGHNESS = mix(hand_roughness, tool_roughness, mask);
}
"""
## 黄金锤按压染：锤体金色、握锤的手保留肤色，用料表面的局部 Y 分界，避免整只手被染成金色
const GOLDEN_SHADER_CODE := """
shader_type spatial;
uniform vec3 hammer_color : source_color = vec3(0.85, 0.65, 0.3);
uniform vec3 hand_color : source_color = vec3(0.91, 0.60, 0.45);
uniform float hand_max_y = 0.12;
uniform float hand_blend = 0.03;
uniform float hammer_metallic = 0.3;
uniform float hammer_roughness = 0.4;
uniform float hand_roughness = 0.75;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	float mask = smoothstep(hand_max_y - hand_blend, hand_max_y + hand_blend, local_pos.y);
	ALBEDO = mix(hand_color, hammer_color, mask);
	METALLIC = mix(0.0, hammer_metallic, mask);
	ROUGHNESS = mix(hand_roughness, hammer_roughness, mask);
}
"""
var _grip_model: Node3D
var _grip_path := ""


func _pose_fist(skel: Skeleton3D) -> void:
	## 把解剖手骨架掰成攥柄拳：掌指→近节→中节→远节 逐节递增弯。
	var flex := {
		"index": [0.25, 0.95, 1.15, 0.65],
		"midd": [0.25, 1.0, 1.2, 0.7],
		"ring": [0.3, 0.95, 1.1, 0.6],
		"pinky": [0.35, 0.85, 1.0, 0.55],
		"thumb": [0.2, 0.5, 0.6, 0.35],
	}
	for finger in flex:
		var angles: Array = flex[finger]
		var segs := ["meta", "prox", "midd", "dist"]
		for i in range(segs.size()):
			var idx := skel.find_bone(finger + "_" + segs[i])
			if idx < 0:
				continue # 拇指没有 midd
			var rest := skel.get_bone_rest(idx).basis.get_rotation_quaternion()
			skel.set_bone_pose_rotation(idx, rest * Quaternion(Vector3(1, 0, 0), angles[i]))


func _ready() -> void:
	size = Vector2i(VIEW_SIZE, VIEW_SIZE)
	transparent_bg = true
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_build()


func _material(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.metallic_specular = 0.55 if metallic > 0.0 else 0.2
	return mat


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl := Vector3.ONE) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = mat
	item.position = pos
	item.scale = scl
	parent.add_child(item)
	return item


func _cylinder(radius: float, height: float, segments := 24) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	return mesh


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 8
	return mesh


func _build() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.35
	camera.position = Vector3(0.0, 7.0, 0.01)
	# 正上方俯视；指定屏幕上方向，避免相机朝下时 up 向量与视线平行。
	camera.look_at_from_position(camera.position, Vector3(0.0, 0.20, 0.0), Vector3(0, 0, -1))
	camera.current = true
	add_child(camera)
	var key := DirectionalLight3D.new()
	key.position = Vector3(-4.2, 2.4, 3.4)
	key.light_energy = 0.9
	key.look_at_from_position(key.position, Vector3.ZERO)
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.position = Vector3(3.2, 1.6, -4)
	fill.light_energy = 0.25
	fill.look_at_from_position(fill.position, Vector3.ZERO)
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.position = Vector3(-2.5, 2.0, -3.0)
	rim.light_energy = 0.45
	rim.light_color = Color(1.0, 0.86, 0.72)
	rim.look_at_from_position(rim.position, Vector3.ZERO)
	add_child(rim)
	if use_obj and ResourceLoader.exists(OBJ_PATH):
		_build_obj_hammer()
		return
	if use_grip_asset and ResourceLoader.exists(GRIP_ASSET):
		_build_grip_asset()
		return
	var hammer := Node3D.new()
	# 锤子平放在桌面平面：从上往下看时，锤头在远端、锤柄朝玩家方向延伸。
	hammer.rotation.x = PI / 2.0
	hammer.rotation.z = -0.48
	add_child(hammer)
	# 对齐原版 Bills Must Be Paid：深藏青低多边形羊角锤 + 红橙短柄 + 粉色拳头黑护腕。
	var navy := _material(Color("#2e3a58"), 0.55) # 锤头藏青：哑光低多边形
	var navy_light := _material(Color("#3b4a72"), 0.5) # 打击面端亮一档，区分方向
	var handle_red := _material(Color("#c4573b"), 0.6) # 红橙短柄
	# 柄：短而直，上段被拳头握住
	_mesh(hammer, _cylinder(0.11, 1.15), handle_red, Vector3(0, 0.32, 0))
	_mesh(hammer, _cylinder(0.125, 0.14), handle_red, Vector3(0, -0.22, 0)) # 柄头防脱的加粗节
	# 锤头：打击面（六棱柱，低多边形棱角）→ 楔形头身 → V 形羊角，头轴垂直于柄。
	# 把圆形击打面转为朝桌面（世界 -Y）；头部抬高，让击打圆面刚好落到桌面高度。
	var face := _mesh(hammer, _cylinder(0.27, 0.34, 6), navy_light, Vector3(-0.55, -0.30, -0.17))
	face.rotation.x = PI / 2.0
	var neck := _mesh(hammer, _cylinder(0.17, 0.14, 6), navy, Vector3(-0.32, -0.30, -0.17))
	neck.rotation.x = PI / 2.0 # 圆头连接颈同样沿竖直击打轴
	var cheek := _mesh(hammer, BoxMesh.new(), navy, Vector3(0.02, -0.30, -0.17))
	cheek.mesh.size = Vector3(0.80, 0.30, 0.24) # 头身：从打击面向羊角渐宽的楔块
	for side in [-1.0, 1.0]:
		var claw := _mesh(hammer, BoxMesh.new(), navy, Vector3(0.36, -0.30 + side * 0.14, -0.17))
		claw.mesh.size = Vector3(0.50, 0.14, 0.18) # 两根羊角张开成 V，劈口朝远端
		claw.rotation.z = side * 0.45
	_build_human_hand(hammer)


func _build_grip_asset(path := GRIP_ASSET) -> void:
	## 一体资产：Blender 建的"手 + 锤"，已在模型空间摆成俯视朝向。
	## 同一套 holder 变换下可换装不同锤子的 hand.glb（背包装备时调用 set_hand_model）。
	if _holder == null:
		_holder = Node3D.new()
		_holder.name = "GripHolder"
		_holder.scale = Vector3.ONE * grip_scale
		# Blender 俯视平面（XY）导出为 glTF 的 XZ 平面，正好与游戏俯视相机（屏幕右=+X，屏幕上=-Z）对齐
		_holder.rotation_degrees = Vector3(grip_pitch_deg, grip_yaw_deg, grip_roll_deg)
		add_child(_holder)
	var scene: PackedScene = load(path)
	if scene == null:
		push_warning("握锤资产缺失：" + path)
		return
	if is_instance_valid(_grip_model):
		_grip_model.visible = false
		_grip_model.queue_free()
		_grip_model = null
	var grip := scene.instantiate() as Node3D
	if grip == null:
		return
	grip.name = "GripAsset"
	_holder.add_child(grip)
	_grip_model = grip
	_grip_path = path
	_tune_swapped_hand(grip, path)


## 切换手持锤模型：path 传空字符串则恢复默认握锤资产
func set_hand_model(path: String) -> void:
	var target := path if path != "" else GRIP_ASSET
	if target == _grip_path and is_instance_valid(_grip_model):
		return
	if not ResourceLoader.exists(target):
		push_warning("握锤资产不存在：" + target)
		return
	if _holder == null and not use_grip_asset:
		return
	_build_grip_asset(target)


## 黄金锤模型本身是无贴图白模：锤体上金色 + 手保留肤色（按局部 Y 分界，不把整只手染金）
static func _tune_golden(root: Node) -> void:
	var sh := Shader.new()
	sh.code = GOLDEN_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("hammer_color", GOLDEN_ALBEDO)
	mat.set_shader_parameter("hand_color", HAND_SKIN)
	mat.set_shader_parameter("hand_max_y", GOLDEN_HAND_MAX_Y)
	mat.set_shader_parameter("hammer_metallic", GOLDEN_METALLIC)
	mat.set_shader_parameter("hammer_roughness", GOLDEN_ROUGHNESS)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, mat)


static var _default_hand_mesh: ArrayMesh
static var _default_hand_mat: StandardMaterial3D
static var _white_tex: ImageTexture

static func _default_hand_material() -> StandardMaterial3D:
	if _default_hand_mat != null:
		return _default_hand_mat
	var sc := load(GRIP_ASSET) as PackedScene
	if sc == null:
		return null
	var root := sc.instantiate()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() < 3:
			continue
		var m := mi.mesh.surface_get_material(2)
		if m is StandardMaterial3D:
			_default_hand_mat = m
			break
	root.free()
	return _default_hand_mat

static func _white_texture() -> ImageTexture:
	if _white_tex != null:
		return _white_tex
	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(img)
	return _white_tex

static func _default_hand_resource() -> ArrayMesh:
	if _default_hand_mesh != null:
		return _default_hand_mesh
	var sc := load(GRIP_ASSET) as PackedScene
	if sc == null:
		return null
	var root := sc.instantiate()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() < 3:
			continue
		var a := mi.mesh.surface_get_arrays(2)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in range(verts.size()):
			verts[i] += norms[i] * HAND_OVERLAY_OFFSET
		a[Mesh.ARRAY_VERTEX] = verts
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var m := mi.mesh.surface_get_material(2)
		if m != null:
			am.surface_set_material(0, m)
		_default_hand_mesh = am
		break
	root.free()
	return _default_hand_mesh


## 换装手锤统一回默认手：手用默认 Skin 材质参数并重铺默认手网格，消除深棕/金色手与高模锯齿缝；
## 锤头/柄保留各自贴图或金色，分界线只影响手，锤头在分界以上。
static func _tune_swapped_hand(root: Node, path: String) -> void:
	var is_golden := path.contains("golden")
	var sh := Shader.new()
	sh.code = SWAP_HAND_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var hand := _default_hand_material()
	if hand != null:
		mat.set_shader_parameter("hand_color", hand.albedo_color)
		mat.set_shader_parameter("hand_roughness", hand.roughness)
	mat.set_shader_parameter("hand_max_y", GOLDEN_HAND_MAX_Y if is_golden else 0.25)
	mat.set_shader_parameter("tool_tex", _white_texture())
	var tool_tex: Texture2D = null
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src is StandardMaterial3D and (src as StandardMaterial3D).albedo_texture != null:
				tool_tex = (src as StandardMaterial3D).albedo_texture
				break
	if tool_tex != null:
		mat.set_shader_parameter("tool_tex", tool_tex)
		mat.set_shader_parameter("use_tool_tex", 1.0)
		mat.set_shader_parameter("tool_color", Color.WHITE)
		mat.set_shader_parameter("tool_roughness", 0.62)
	else:
		mat.set_shader_parameter("use_tool_tex", 0.0)
		mat.set_shader_parameter("tool_color", GOLDEN_ALBEDO if is_golden else Color.WHITE)
		mat.set_shader_parameter("tool_metallic", GOLDEN_METALLIC if is_golden else 0.0)
		mat.set_shader_parameter("tool_roughness", GOLDEN_ROUGHNESS if is_golden else 0.62)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, mat)
	var hand_mesh := _default_hand_resource()
	if hand_mesh != null:
		var overlay := MeshInstance3D.new()
		overlay.name = "DefaultHandOverlay"
		overlay.mesh = hand_mesh
		root.add_child(overlay)

var _holder: Node3D

# 模型局部 -X 为圆形打击面，+Y 从握柄指向锤头。
const FACE_CENTER := Vector3(-0.628, 0.835, -0.035)
const GRIP_CENTER := Vector3(-0.155, -0.315, 0.02)
var swing_driven := false

func pose_strike(elevation: float) -> PackedVector2Array:
	if _holder == null:
		return PackedVector2Array([Vector2(0.385, 0.345), Vector2(0.426, 0.583)])
	swing_driven = true
	# 落地时打击面朝下，沿横轴抬起整件手锤模型。
	var contact := Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT)
	_holder.basis = (Basis(Vector3.RIGHT, elevation) * contact).scaled(Vector3.ONE * grip_scale)
	var camera := get_camera_3d()
	return PackedVector2Array([
		camera.unproject_position(_holder.to_global(FACE_CENTER)) / Vector2(size),
		camera.unproject_position(_holder.to_global(GRIP_CENTER)) / Vector2(size)
	])

func _process(_delta: float) -> void:
	if swing_driven:
		return
	## 每帧同步角度，main.gd 可以在挥锤时实时改 pitch/yaw/roll 做"抬锤-挥砸"
	if _holder != null:
		_holder.rotation_degrees = Vector3(grip_pitch_deg, grip_yaw_deg, grip_roll_deg)


func _build_obj_hammer() -> void:
	## 实验分支：直接用程序化生成的 models/hammer.obj 当光标锤（锤头 OBJ 自带手套方块，另配 3D 手）
	var pivot := Node3D.new()
	pivot.rotation.x = -PI / 2.0 # 平放桌面：局部 -Y（柄方向）映射为世界 +Z（屏幕下方，朝玩家）
	pivot.rotation.z = -0.48
	pivot.scale = Vector3.ONE * 3.0
	pivot.position = Vector3(0.0, 0.0, -0.30)
	add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = load(OBJ_PATH)
	pivot.add_child(mi)
	var hand_holder := Node3D.new()
	hand_holder.rotation.x = PI / 2.0
	hand_holder.rotation.z = -0.48
	hand_holder.scale = Vector3.ONE * 0.8 # 手按酒桶锤尺度设计的，缩小到贴合 OBJ 细柄
	hand_holder.position = Vector3(0.0, 0.0, 0.02)
	add_child(hand_holder)
	_build_human_hand(hand_holder)


func _segment(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	## 两关节之间的一节指骨：胶囊沿 a→b 摆放，长度覆盖两端，接缝由关节球盖住。
	var dir := b - a
	var item := MeshInstance3D.new()
	item.mesh = _capsule(radius, maxf(dir.length(), radius * 2.02))
	item.material_override = mat
	item.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())), (a + b) * 0.5)
	parent.add_child(item)
	return item


func _build_glb_hand(parent: Node3D) -> void:
	## 导入带骨骼的握棍手模型，作为锤子节点的子物体随位置和旋转一起变换。
	var scene: PackedScene = load(GLB_HAND_PATH)
	if scene == null:
		push_warning("握棍手模型尚未导入：" + GLB_HAND_PATH)
		return
	var hand := scene.instantiate() as Node3D
	var holder := Node3D.new()
	holder.position = Vector3(-0.22, 0.22, -0.035)
	parent.add_child(holder)
	holder.add_child(hand)
	# 将 GLTF 的骨骼坐标映射到游戏中的柄轴/腕掌/手背方向。
	hand.scale = Vector3.ONE * 6.0
	hand.quaternion = Quaternion(Vector3.ONE.normalized(), TAU / 3.0)
	if absf(glb_hand_roll) > 0.001:
		hand.quaternion = Quaternion(Vector3.UP, glb_hand_roll) * hand.quaternion
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#e89a73")
	skin.roughness = 0.78
	skin.metallic = 0.0
	_apply_hand_material(hand, skin)


func _apply_hand_material(node: Node, skin: StandardMaterial3D) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = skin
	for child in node.get_children():
		_apply_hand_material(child, skin)


func _build_human_hand(parent: Node3D) -> void:
	## 攥柄拳头：手背整块 + 四指各三节指骨（关节球做指节凸起）+ 两节斜扣拇指 + 黑护腕。
	## 局部约定：柄轴 = Y（+Y 朝玩家），镜头在 -Z 一侧，锤头在 -X。
	if use_glb_hand:
		_build_glb_hand(parent)
		return
	var skin := _material(Color("#eda57f"), 0.75)
	var joint_mat := _material(Color("#e2946e"), 0.8) # 关节略深一档，指节分段才看得清
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 24
	sphere.rings = 12
	# 手背：压扁椭球，朝镜头一侧隆起成拳背
	_mesh(parent, sphere, skin, Vector3(0.04, 0.58, -0.08), Vector3(0.70, 0.55, 0.36))
	# 四指：指根在 +X 侧，先横跨柄身前侧，再绕过 -X 侧收进柄后；长短按指序递变
	var finger_len := [1.00, 1.06, 1.02, 0.90] # 食/中指长，小指短
	for i in range(4):
		var y := 0.78 - float(i) * 0.105
		var s: float = finger_len[i]
		var knuckle := Vector3(0.22, y, -0.14)
		var pts := [
			Vector3(0.22 - 0.20 * s, y, -0.21), # 近节：跨过柄身前侧
			Vector3(0.22 - 0.34 * s, y - 0.01, -0.07), # 中节：绕到柄左侧
			Vector3(0.22 - 0.40 * s, y - 0.02, 0.09) # 远节：收到柄后（被柄挡住）
		]
		var prev := knuckle
		var r := 0.060
		for p in pts:
			_segment(parent, prev, p, r, skin)
			_mesh(parent, sphere, joint_mat, p, Vector3.ONE * r * 2.1) # 关节球：指节凸起
			prev = p
			r *= 0.88 # 指尖略细
		_mesh(parent, sphere, joint_mat, knuckle, Vector3.ONE * 0.16) # 掌指关节
	# 拇指：两节，从掌侧斜 45° 扣下来压在四指根部
	var t0 := Vector3(0.26, 0.40, -0.12)
	var t1 := Vector3(0.10, 0.34, -0.22)
	var t2 := Vector3(-0.06, 0.31, -0.20)
	_segment(parent, t0, t1, 0.072, skin)
	_segment(parent, t1, t2, 0.058, skin)
	_mesh(parent, sphere, joint_mat, t1, Vector3.ONE * 0.17)
	# 手腕、黑护腕、出画的小臂
	_mesh(parent, _cylinder(0.155, 0.24), skin, Vector3(0.02, 0.90, -0.06))
	_mesh(parent, _cylinder(0.19, 0.15), _material(Color("#26262c"), 0.7), Vector3(0.02, 0.985, -0.06))
	_mesh(parent, _cylinder(0.165, 0.40), skin, Vector3(0.02, 1.15, -0.06))
