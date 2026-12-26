extends SubViewport
class_name Pig3D

## 程序化生成的 3D 小猪存钱罐：一个 SubViewport 装一只，main.gd 的 _draw() 把纹理贴到 pig.position。
## 本机没有 Blender，也没有外部 .glb，全部用 Godot 内置图元（球体 / 圆柱 / 方块 / 圆环）拼装。
## 造型要点：复古脏粉釉面存钱罐 —— 旧陶瓷/瓷釉玩具质感，哑光带一点釉面反光，
## 黑线五官磨损，掉漆处露浅米白陶底，细小划痕与旧玩具磕碰痕迹。
## headless 下渲染驱动是 dummy（纹理无像素），main.gd 会自动回退 2D 自绘，不影响冒烟测试。

## 纹理分辨率。小猪在屏幕上约 92px；192px 视口让鼻孔、眼睛和陶瓷高光缩放后仍清楚。
## 24 只 × 192² 约 0.88M 像素/帧，保持在可控范围内。
const VIEW_SIZE := 192

## 相机俯角（弧度）。桌面 desk3d 与猪必须用同一档，否则猪会像立在桌面上。
## 调试时截图脚本可改 pig3d.cam_pitch_override 一次跑多个角度对照。
const CAM_PITCH := 0.78 # 45°：桌面 desk3d 是 62°，但太陡会把整张脸压到画面底边——45° 眼珠/鼻孔才可读
const CAM_DIST := 4.949 # 相机到目标点的距离
const BANK_ASSET := "res://assets/models/pig_bank.glb" # 用户雕塑的存钱罐（2.8万面，脸朝 +Z；UV+4096 烘焙贴图，条纹另烘在顶点色里）
const GREEN_ASSET := "res://assets/models/pig_green_low.glb" # 洗牌绿猪：原 GLB 是 Draco 100万面，已解压/焊接/减面到 3万面；UV 与粉猪不同，必须用自带网格
const SHORTLOG_ASSET := "res://assets/models/pig_short_log.glb" # 短圆木猪：原 GLB Draco 100万面，减面到 3万面；自带木纹 UV 与五官，替代旧木纹换皮猪
const SHORTLOG_ALBEDO := "res://assets/models/pig_short_log_albedo.webp" # 短圆木猪自带 albedo（木纹+怒眉+眼鼻）
const PINK2_ASSET := "res://assets/models/pig_pink2.glb" # 新粉猪：原 GLB Draco 100万面，减面到 3万面；自带粉色贴图+怒眉五官，替代旧粉猪雕塑
const PINK2_ALBEDO := "res://assets/models/pig_pink2_albedo.webp" # 新粉猪自带 albedo（粉色+怒眉+眼鼻）
## 新粉猪贴图的染色系数（乘在贴图上）。贴图原色偏白（约 #e9cddb），什么都不乘会淡得发白；
## 乘这一层淡粉就是"一眼看得出是粉色、但不发红"。想整体调粉猪的粉度只改这一行。
const PINK2_TINT := Color(0.90, 0.74, 0.77)
const BLUE_ASSET := "res://assets/models/pig_blue.glb" # 蓝猪：原 GLB Draco 100万面，减面到 3万面；自带灰蓝贴图+怒眉五官，保留原色
const BLUE_ALBEDO := "res://assets/models/pig_blue_albedo.webp" # 蓝猪自带 albedo（灰蓝+粉鼻粉耳）
const WINGED_ASSET := "res://assets/models/pig_winged.glb" # 翅膀猪：原 GLB Draco 5万面，减面到 3万面；自带奶油白贴图+白翅膀，保留原色
const WINGED_ALBEDO := "res://assets/models/pig_winged_albedo.webp" # 翅膀猪自带 albedo（奶油白+白翅膀+粉鼻）
const BLACKGOLD_ASSET := "res://assets/models/pig_blackgold.glb" # 黑金猪：原 GLB Draco 100万面，焊接+减面到 3万面；自带黑金贴图，保留原色
const BLACKGOLD_ALBEDO := "res://assets/models/pig_blackgold_albedo.webp" # 黑金猪自带 albedo（黑底+金纹+五官）
const REDWING_ASSET := "res://assets/models/pig_redwing.glb" # 红翅膀猪：原 GLB Draco 5万面，焊接+减面到 3万面；自带红翼贴图，保留原色
const REDWING_ALBEDO := "res://assets/models/pig_redwing_albedo.webp" # 红翅膀猪自带 albedo（粉身+红翅膀+五官）
const PINK_ALBEDO := "res://assets/models/pig_bank_albedo.webp" # 旧雕塑自带 albedo：其他换皮猪仍用它，怒眉/眼珠/鼻孔都是画上去的
# 用户新导出的两只猪：几何和粉猪完全一样（同一雕塑），只有烘焙贴图不同。
# piggy_bank_2 = 木纹原木色，piggy_bank_3 = 奶白底红蓝波点。抽贴图换皮，不重复塞 100 万面网格。
const WOOD_ALBEDO := "res://assets/models/pig_wood_albedo.webp"
const DOTS_ALBEDO := "res://assets/models/pig_dots_albedo.webp"
# 猪猪洗牌绿猪的 albedo（从原 GLB 提取）；配合 GREEN_ASSET 的自带 UV 才不会把墨镜贴歪。
const GREEN_ALBEDO := "res://assets/models/pig_green_low_albedo.webp"
const BANK_SCALE := 1.45 # 雕塑在视口里的整体缩放（1.32 用户仍嫌小；1.45+眼珠细节无裁边）
const BODY_LENGTH := 1.18 # 体长系数：所有猪沿头尾方向（模型 +Z）统一拉长一点，保留宽度/高度不变
static var cam_pitch_override := 0.0


## 给商店陈列架复用完整游戏猪模型，不创建 SubViewport，直接返回可摆放的 3D 网格节点。
static func make_display_model(pig_type: Dictionary) -> Node3D:
	var builder := Pig3D.new()
	var model := Node3D.new()
	model.position = Vector3(0.0, -0.05, 0.0)
	builder._root3d = model
	builder._build_bank(model)
	builder.apply_type(pig_type)
	builder.free()
	return model

var _root3d: Node3D
var _cam: Camera3D # 调试时可运行时改俯角（对照桌面角度）
var _body: MeshInstance3D
var _body_mat: StandardMaterial3D
var _accent_mat: StandardMaterial3D # 鼻 / 耳 / 腿 / 尾：整体换色时一起换，否则会出现粉鼻金身
var _eye_mat: StandardMaterial3D # 眼珠（催债猪靠一双红眼来警告）
var _blush_mat: StandardMaterial3D # 腮红
var _coin: MeshInstance3D # 投币口上插着的那枚币
var _inner: Node3D # 罐子里攒着的那一堆钱（玻璃猪才看得见）
var _hat: Node3D # 西部牛仔帽（pig_types 里 "hat": true 才显示）
var _bandana: Node3D # 红三角巾（"bandana": true）
var _star: Node3D # 胸前警长星（"star": true）
var _body_base_scale := Vector3(1.13, 0.99, 1.04) # 轻微不对称，手工陶器不会是完美椭球
var _detail_parts: Array[MeshInstance3D] = [] # 程序化瞳孔/鼻孔：粉猪用贴图里的细节，要隐藏这些球
var asset_variant := "" # "green" = 用绿猪自己的网格/UV；必须在 add_child 之前赋值
static var _pink_tex: Texture2D # 雕塑自带 albedo（4096 烘焙：怒眉/眼珠/鼻孔/耳内粉）
static var _wood_tex: Texture2D # 木纹猪 albedo
static var _dots_tex: Texture2D # 波点猪 albedo
static var _green_tex: Texture2D # 洗牌目标绿猪 albedo
static var _shortlog_tex: Texture2D # 短圆木猪自带 albedo
static var _pink2_tex: Texture2D # 新粉猪自带 albedo
static var _blue_tex: Texture2D # 蓝猪自带 albedo
static var _winged_tex: Texture2D # 翅膀猪自带 albedo
static var _blackgold_tex: Texture2D # 黑金猪自带 albedo
static var _redwing_tex: Texture2D # 红翅膀猪自带 albedo
var _bank_main: Node3D # 主雕塑（piggy/green/dots 等换皮猪用）
var _shortlog_bank: Node3D # 短圆木猪雕塑（wood 猪种显示）
var _shortlog_body: MeshInstance3D
var _shortlog_mat: StandardMaterial3D
var _pink2_bank: Node3D # 新粉猪雕塑（piggy 猪种显示）
var _pink2_body: MeshInstance3D
var _pink2_mat: StandardMaterial3D
var _blue_bank: Node3D # 蓝猪雕塑（blue 猪种显示）
var _blue_body: MeshInstance3D
var _blue_mat: StandardMaterial3D
var _winged_bank: Node3D # 翅膀猪雕塑（winged 猪种显示）
var _winged_body: MeshInstance3D
var _winged_mat: StandardMaterial3D
var _blackgold_bank: Node3D # 黑金猪雕塑（blackgold 猪种显示）
var _blackgold_body: MeshInstance3D
var _blackgold_mat: StandardMaterial3D
var _redwing_bank: Node3D # 红翅膀猪雕塑（redwing 猪种显示）
var _redwing_body: MeshInstance3D
var _redwing_mat: StandardMaterial3D
static var _grain_tex: ImageTexture # 雕刻颗粒法线贴图（8 只猪共用一份）
static var _pig_glaze_tex: ImageTexture # 旧陶瓷釉面+磨损掉漆贴图（全部猪共用一份）
var _base_color := Color("#f2999b") # 陶瓷粉（原 #f7c2bf 太淡发白，用户要求加深）
var _hurt_color := Color("#d98f95") # 裂了以后暗一号


func _ready() -> void:
	size = Vector2i(VIEW_SIZE, VIEW_SIZE)
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	own_world_3d = true # 关键：父节点是 2D，必须自带 3D 世界才会渲染
	_build_scene()


func _build_scene() -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.9
	_cam = cam
	var pitch := cam_pitch_override if cam_pitch_override > 0.0 else CAM_PITCH
	cam.position = Vector3(0.0, CAM_DIST * sin(pitch), CAM_DIST * cos(pitch))
	cam.look_at_from_position(cam.position, Vector3(0.0, 0.08, 0.0))
	cam.current = true
	add_child(cam)

	# 注意：节点还没入树，必须用 look_at_from_position（look_at 会报 "Node not inside tree"）
	var key := DirectionalLight3D.new()
	key.position = Vector3(2.0, 3.0, 4.0)
	key.look_at_from_position(key.position, Vector3.ZERO)
	key.light_energy = 1.25
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.position = Vector3(-3.0, -1.0, 2.0)
	fill.look_at_from_position(fill.position, Vector3.ZERO)
	fill.light_energy = 0.5
	add_child(fill)

	_root3d = Node3D.new()
	_root3d.position = Vector3(0.0, -0.05, 0.0)
	add_child(_root3d)
	_build_bank(_root3d)


## 运行时改俯角：截图脚本用它把猪和桌面拉到同一档角度做对照
func set_cam_pitch(pitch: float) -> void:
	if _cam == null:
		return
	_cam.position = Vector3(0.0, CAM_DIST * sin(pitch), CAM_DIST * cos(pitch))
	_cam.look_at_from_position(_cam.position, Vector3(0.0, 0.08, 0.0))


## 釉面颗粒：用 simplex 噪声的梯度现场算一张法线贴图，让表面不再是完美光滑的塑料感
func _grain_texture() -> ImageTexture:
	if _grain_tex != null:
		return _grain_tex
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.09
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var strength := 1.5 # 越大颗粒越明显；太大会像毛绒/砂纸，失去瓷感
	for y in range(size):
		for x in range(size):
			var h := n.get_noise_2d(float(x), float(y))
			var nx := -(n.get_noise_2d(float(x + 1), float(y)) - h) * strength
			var ny := -(n.get_noise_2d(float(x), float(y + 1)) - h) * strength
			var inv := 1.0 / sqrt(nx * nx + ny * ny + 1.0)
			img.set_pixel(x, y, Color(nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, inv * 0.5 + 0.5))
	_grain_tex = ImageTexture.create_from_image(img)
	return _grain_tex


## 哑光釉面：这是一只陶土烧出来的存钱罐，不是电镀的。
## clearcoat 是那道晃眼的清漆高光，metallic_specular 是镜面反射强度 —— 两者都压到最低，
## 只留一点点柔和的漫反射高光和边缘补光（rim），否则哑光之后物体会"糊"进背景里失去体积。
func _ceramic(color: Color, rough := 0.62, grain := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.0 # 陶土没有金属：metallic 一上去就变成"镀了一层金属漆"
	m.roughness = rough
	m.metallic_specular = 0.16
	m.clearcoat = 0.0
	m.clearcoat_roughness = 1.0
	m.rim = 0.07 # 边缘补光：哑光材质靠它把轮廓从背景里拉出来
	m.rim_tint = 0.55
	if grain:
		m.normal_enabled = true
		m.normal_texture = _grain_texture()
		m.normal_scale = 0.28 # 轻微起伏即可，不能盖过釉面高光
		m.uv1_scale = Vector3(2.0, 2.0, 2.0)
	return m


## 玻璃罐身：半透明 + 露出里面攒的钱。透明 ≠ 金属反光，光泽靠低 roughness，不靠 metallic
func _glassify(m: StandardMaterial3D, alpha: float) -> void:
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = alpha
	m.roughness = 0.18
	m.metallic = 0.0
	m.metallic_specular = 0.1
	m.rim = 0.12 # 玻璃的边缘更亮一点，才像玻璃而不是像雾
	m.normal_enabled = false # 陶土颗粒会把玻璃糊成磨砂，里面的钱就看不见了


## 搪瓷条纹：现场画一张双色条纹贴图，按颜色组合缓存（同一套颜色只生成一次）
static var _stripe_cache: Dictionary

func _stripe_texture(base: Color, stripe: Color) -> ImageTexture:
	var key := base.to_html(false) + "_" + stripe.to_html(false)
	if _stripe_cache.has(key):
		return _stripe_cache[key]
	var size := 128
	var band := 16 # 条纹宽度（像素）：128/16 = 8 段
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			img.set_pixel(x, y, stripe if (x / band) % 2 == 0 else base)
	var tex := ImageTexture.create_from_image(img)
	_stripe_cache[key] = tex
	return tex


## 旧陶瓷釉面存钱罐贴图：脏粉釉底（近白偏暖灰，乘上猪本色=灰脏粉）+ 灰尘油渍污痕
## + 细小划痕磕碰，掉漆处露出浅米白陶底。釉面烘成近白：乘上 albedo_color 后釉面=脏粉釉。
func _glaze_pig_texture() -> ImageTexture:
	if _pig_glaze_tex != null:
		return _pig_glaze_tex
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var clay_dark := Color("#e8dbc9") # 掉漆露出的陶底：浅米白偏陶土色
	var clay_light := Color("#f4ebdf")
	var glaze := Color(0.95, 0.90, 0.89) # 釉底：近白偏暖灰，乘上猪本色就是脏粉而不是艳粉
	var n_stain := FastNoiseLite.new() # 灰尘/油渍：低频大块污痕
	n_stain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_stain.frequency = 0.045
	var n_mottle := FastNoiseLite.new() # 釉面中频色斑：陶土底色的轻微不均匀
	n_mottle.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n_mottle.frequency = 0.11
	var n_chip := FastNoiseLite.new() # 掉漆：极低频，全图只有 2~3 块
	n_chip.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_chip.frequency = 0.022
	var n_edge := FastNoiseLite.new()
	n_edge.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n_edge.frequency = 0.5
	for y in range(size):
		for x in range(size):
			# 陶底：轻微陶土色斑，只在掉漆处可见
			var mb := n_mottle.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var c := clay_dark.lerp(clay_light, mb)
			# 完整釉面为底（约九成面积），掉漆只在少数磨损大块露陶底：
			# 过渡带窄（近乎二值），釉面干净、掉漆边缘参差不齐。
			var pm := n_chip.get_noise_2d(float(x), float(y)) + n_edge.get_noise_2d(float(x), float(y)) * 0.15
			var glaze_cover := clampf((pm + 0.26) * 6.5, 0.0, 1.0)
			c = c.lerp(glaze, glaze_cover)
			# 灰尘油渍：低频暖灰污痕，轻微压暗（旧道具的陈旧感，不是黑泥）
			var st := n_stain.get_noise_2d(float(x) * 0.8, float(y))
			if st > 0.12:
				c = c.darkened(clampf((st - 0.12) * 0.24, 0.0, 0.15))
			img.set_pixel(x, y, c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	# 细小划痕：短、浅，旧存钱罐的正常磨损
	for i in range(34):
		var px := rng.randf_range(0.0, float(size))
		var py := rng.randf_range(0.0, float(size))
		var ang := rng.randf_range(-0.5, 0.5) + (PI * 0.5 if rng.randf() < 0.5 else 0.0)
		var ln := rng.randf_range(5.0, 22.0)
		var shade := -0.05 if rng.randf() < 0.6 else 0.04
		for s in range(int(ln)):
			var xx := posmod(int(px + cos(ang) * float(s)), size)
			var yy := posmod(int(py + sin(ang) * float(s)), size)
			var pc := img.get_pixel(xx, yy)
			img.set_pixel(xx, yy, Color(clampf(pc.r + shade, 0.0, 1.0), clampf(pc.g + shade, 0.0, 1.0), clampf(pc.b + shade, 0.0, 1.0)))
	# 少量磕碰小凹点
	for i in range(24):
		var px2 := rng.randi_range(0, size - 2)
		var py2 := rng.randi_range(0, size - 2)
		var dd := rng.randf_range(0.03, 0.09)
		for oy in range(2):
			for ox in range(2):
				img.set_pixel(px2 + ox, py2 + oy, img.get_pixel(px2 + ox, py2 + oy).darkened(dd))
	_pig_glaze_tex = ImageTexture.create_from_image(img)
	return _pig_glaze_tex


## 复古脏粉釉面陶瓷材质：哑光为主、带一点柔和釉面反光（轻 clearcoat），无金属；
## 釉色乘在贴图上（釉面近白=显脏粉釉色，掉漆处=显陶底色），叠轻微颗粒法线。
func _glazed(color: Color, rough := 0.55, tex := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.0
	m.roughness = rough
	m.metallic_specular = 0.3 # 釉面的柔和镜面反射（不是塑料那种亮面）
	m.clearcoat = 0.25 # 一层薄釉：高光柔和不剛眼（负面项：釉面高光过强）
	m.clearcoat_roughness = 0.6
	m.rim = 0.08 # 轮廓补光，把猪从桌面背景里分离出来
	m.rim_tint = 0.5
	if tex:
		m.albedo_texture = _glaze_pig_texture()
		m.normal_enabled = true
		m.normal_texture = _grain_texture()
		m.normal_scale = 0.15 # 釉面轻微不均匀起伏，不是塑料的完美平滑
	m.uv1_scale = Vector3.ONE
	return m


## 罐子里攒的钱：一堆歪歪斜斜塞进去的硬币。只有玻璃罐会把它显示出来 —— 一眼看得见里面有货，
## 所以它最诱人；代价是它一锤就碎（碎得快，但你也留不住它）。
func _build_inner_coins(parent: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.visible = false
	parent.add_child(holder)
	var mat := _ceramic(Color("#eab948"), 0.45, false)
	# 一点点自发光：隔着半透明的罐壁也看得见里面有钱。这不是"反光"，是让暗部的硬币不发灰
	mat.emission_enabled = true
	mat.emission = Color("#7a5a18")
	mat.emission_energy_multiplier = 1.0
	for i in range(9):
		var cm := CylinderMesh.new()
		cm.top_radius = 0.19
		cm.bottom_radius = 0.19
		cm.height = 0.05
		cm.radial_segments = 14
		# 塞在罐子中下部（不是最底）：贴底会被腿和阴影吃掉，看不见就等于白做
		var c := _part(holder, cm, mat, Vector3(
			randf_range(-0.26, 0.26), -0.18 + float(i) * 0.075, randf_range(-0.15, 0.15)))
		c.rotation = Vector3(randf_range(-0.3, 0.3), randf(), randf_range(-0.3, 0.3))
	return holder


func _part(parent: Node3D, mesh: Mesh, mat: StandardMaterial3D, pos: Vector3, scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale
	parent.add_child(mi)
	return mi


func _build_bank(parent: Node3D) -> void:
	# 材质仍按猪种换色；色釉磨损贴图不再用（雕塑无 UV，纹理采样会塌成单点）
	_body_mat = _glazed(_base_color, 0.55, false)
	_accent_mat = _glazed(_hurt_color, 0.55, false)
	_eye_mat = _ceramic(Color("#332a21"), 0.3, false)
	_blush_mat = _ceramic(Color("#e8a49e"), 0.55)
	_inner = _build_inner_coins(parent) # 只有玻璃罐才把它打开

	# 用户雕塑的存钱罐：单网格自带怒眉/耳朵/鼻孔/投币口/四条腿，减面 2.8 万。
	# glTF 坐标系里脸朝 +Z、头顶 +Y（Blender -Y 脸经导出器自动转换，无需手动旋转）。
	var is_green := asset_variant == "green"
	var scene: PackedScene = load(GREEN_ASSET if is_green else BANK_ASSET)
	var bank: Node3D = scene.instantiate()
	bank.name = "BankSculpt"
	# 绿猪模型和粉猪不是同一个雕塑：轮廓更宽、耳朵更高，整体缩一点才和桌面上的猪同档。
	bank.scale = Vector3(1.0, 1.0, BODY_LENGTH) * (BANK_SCALE * (0.78 if is_green else 1.0))
	parent.add_child(bank)
	_bank_main = bank
	_body = _find_first_mesh(bank)
	if _body != null:
		_body.material_override = _body_mat # 覆盖雕塑自带材质，猪种换色走这里
	_body_base_scale = Vector3.ONE # 呼吸缩放的基准（update_visual 会乘上去）；体长拉长已做在 bank 整体 scale 上，五官会跟着一起

	# 雕塑自带凸眼珠（最凸点 z≈1.0）和鼻孔，但同色釉面下几乎读不出来：
	# 深色球要嵌进眼珠/鼻头里（球心收进表面内），靠相交面积形成"大眼睛/大鼻孔"，
	# 悬在表面外会像浮点。坐标是 glTF 导入空间（网格分析实测）。
	var pupil_mesh := SphereMesh.new()
	pupil_mesh.radius = 0.095
	pupil_mesh.height = 0.19
	pupil_mesh.radial_segments = 16
	pupil_mesh.rings = 8
	for sx in [-0.188, 0.188]:
		_detail_parts.append(_part(bank, pupil_mesh, _eye_mat, Vector3(sx, 0.17, 0.90)))
	var nostril_mesh := SphereMesh.new()
	nostril_mesh.radius = 0.065
	nostril_mesh.height = 0.13
	nostril_mesh.radial_segments = 12
	nostril_mesh.rings = 6
	for sx in [-0.105, 0.105]:
		_detail_parts.append(_part(bank, nostril_mesh, _eye_mat, Vector3(sx, -0.05, 0.92)))

	# 粉猪用雕塑自带贴图（怒眉/眼珠/鼻孔画在 4096 图里，比几何球精致）；其余猪种纯色换皮
	if _pink_tex == null:
		_pink_tex = load(PINK_ALBEDO) as Texture2D

	# 投币口上插着的硬币：雕塑自带投币口凹槽（头顶 y≈0.66），金币插在上面一眼看出是存钱罐
	var gold_mat := _ceramic(Color("#e0b552"), 0.4, false) # 哑光黄铜
	var coin_mesh := CylinderMesh.new()
	coin_mesh.top_radius = 0.20
	coin_mesh.bottom_radius = 0.20
	coin_mesh.height = 0.05
	coin_mesh.radial_segments = 22
	_coin = _part(parent, coin_mesh, gold_mat, Vector3(0.0, 0.74, 0.02)) # 催债猪要把它藏起来
	_coin.rotation = Vector3(PI / 2.0, 0.0, 0.26)

	# 短圆木猪走懒加载（见 _ensure_shortlog）：只在真正切到 wood 猪种时才建。
	# 不能在这里无条件加载 —— 会消耗随机数、改变洗牌换位序列，绿猪洗牌测试依赖那个序列。

	_build_western(parent) # 西部配件一次建好、默认全藏，apply_type 按种类开关


## 懒加载短圆木猪雕塑：自带网格+木纹 UV+五官，替代旧的"粉猪网格换木纹贴图"。
## 只在 wood 猪种首次出现时建一次，之后猪重生换皮只切可见性（不重建网格）。
func _ensure_shortlog() -> void:
	if _shortlog_bank != null:
		return
	if _shortlog_tex == null:
		_shortlog_tex = load(SHORTLOG_ALBEDO) as Texture2D
	var sl_scene: PackedScene = load(SHORTLOG_ASSET)
	if sl_scene == null:
		return
	var sl: Node3D = sl_scene.instantiate()
	sl.name = "ShortLogSculpt"
	sl.scale = Vector3.ONE * (BANK_SCALE * 0.78) # 与绿猪同档：新猪比粉猪宽
	_root3d.add_child(sl)
	_shortlog_body = _find_first_mesh(sl)
	_shortlog_mat = _glazed(Color.WHITE, 0.78, false)
	_shortlog_mat.albedo_texture = _shortlog_tex
	if _shortlog_body != null:
		_shortlog_body.material_override = _shortlog_mat
	sl.visible = false
	_shortlog_bank = sl


## 懒加载新粉猪雕塑：自带网格+粉色 UV+怒眉五官，替代旧的"主雕塑换粉色贴图"。
## 只在 piggy 猪种首次出现时建一次，之后换皮只切可见性。绿猪/木猪等变体不受影响。
func _ensure_pink2() -> void:
	if _pink2_bank != null:
		return
	if _pink2_tex == null:
		_pink2_tex = load(PINK2_ALBEDO) as Texture2D
	var p2_scene: PackedScene = load(PINK2_ASSET)
	if p2_scene == null:
		return
	var p2: Node3D = p2_scene.instantiate()
	p2.name = "Pink2Sculpt"
	p2.scale = Vector3.ONE * (BANK_SCALE * 0.78) # 新粉猪和绿猪/木猪同宽，缩一档才和桌面同尺寸
	_root3d.add_child(p2)
	_pink2_body = _find_first_mesh(p2)
	_pink2_mat = _glazed(Color.WHITE, 0.78, false)
	_pink2_mat.albedo_texture = _pink2_tex
	if _pink2_body != null:
		_pink2_body.material_override = _pink2_mat
	p2.visible = false
	_pink2_bank = p2


## 懒加载自带贴图的独立雕塑（蓝猪/翅膀猪）：保留模型原色，不换色不染色。
## 只在对应猪种首次出现时建一次；用参数回写 bank/body/mat，避免为两只猪写两遍。
func _ensure_standalone(asset_path: String, albedo_path: String, node_name: String,
		tex: Texture2D, out: Array) -> void:
	var scene: PackedScene = load(asset_path)
	if scene == null:
		return
	var inst: Node3D = scene.instantiate()
	inst.name = node_name
	inst.scale = Vector3(1.0, 1.0, BODY_LENGTH) * (BANK_SCALE * 0.78) # 自带雕塑比粉猪宽，缩一档才和桌面同尺寸；Z 拉长体长
	_root3d.add_child(inst)
	var body := _find_first_mesh(inst)
	var mat := _glazed(Color.WHITE, 0.78, false) # albedo 用纯白，贴图原色原样显示
	mat.albedo_texture = tex
	if body != null:
		body.material_override = mat
	inst.visible = false
	out[0] = inst
	out[1] = body
	out[2] = mat


func _ensure_blue() -> void:
	if _blue_bank != null:
		return
	if _blue_tex == null:
		_blue_tex = load(BLUE_ALBEDO) as Texture2D
	var out: Array = [null, null, null]
	_ensure_standalone(BLUE_ASSET, BLUE_ALBEDO, "BlueSculpt", _blue_tex, out)
	_blue_bank = out[0]
	_blue_body = out[1]
	_blue_mat = out[2]


func _ensure_winged() -> void:
	if _winged_bank != null:
		return
	if _winged_tex == null:
		_winged_tex = load(WINGED_ALBEDO) as Texture2D
	var out: Array = [null, null, null]
	_ensure_standalone(WINGED_ASSET, WINGED_ALBEDO, "WingedSculpt", _winged_tex, out)
	_winged_bank = out[0]
	_winged_body = out[1]
	_winged_mat = out[2]


func _ensure_blackgold() -> void:
	if _blackgold_bank != null:
		return
	if _blackgold_tex == null:
		_blackgold_tex = load(BLACKGOLD_ALBEDO) as Texture2D
	var out: Array = [null, null, null]
	_ensure_standalone(BLACKGOLD_ASSET, BLACKGOLD_ALBEDO, "BlackGoldSculpt", _blackgold_tex, out)
	_blackgold_bank = out[0]
	_blackgold_body = out[1]
	_blackgold_mat = out[2]


func _ensure_redwing() -> void:
	if _redwing_bank != null:
		return
	if _redwing_tex == null:
		_redwing_tex = load(REDWING_ALBEDO) as Texture2D
	var out: Array = [null, null, null]
	_ensure_standalone(REDWING_ASSET, REDWING_ALBEDO, "RedWingSculpt", _redwing_tex, out)
	_redwing_bank = out[0]
	_redwing_body = out[1]
	_redwing_mat = out[2]


## 找到 GLB 实例里的第一个网格节点（雕塑是单网格）
func _find_first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for child in node.get_children():
		var found := _find_first_mesh(child)
		if found != null:
			return found
	return null


## 西部酒馆配件：牛仔帽、红三角巾、警长星。每只猪都在 _build_bank 里建好一份存成成员变量，
## 默认隐藏；apply_type 按 pig_types 的布尔键（hat / bandana / star）开关 —— 换种类不重建网格。
## 位置/尺寸按雕塑体型重新校准（雕塑比旧程序化猪体矮胖：头顶 y≈0.66，胸面 z≈0.85）。
func _build_western(parent: Node3D) -> void:
	var leather := _ceramic(Color("#8a5a2e"), 0.9, false) # 帽子的粗糙皮革
	var leather_dark := _ceramic(Color("#5d3b1e"), 0.9, false) # 帽带
	var fabric := _ceramic(Color("#b8322a"), 0.85, false) # 三角巾红布
	var star_gold := _ceramic(Color("#e0b552"), 0.35, false) # 警长星：哑光黄铜

	# 牛仔帽：压扁球帽冠 + 扁圆柱帽檐 + 一圈帽带，歪一点扣在头顶
	_hat = Node3D.new()
	_hat.visible = false
	_hat.position = Vector3(-0.07, 0.80, -0.22) # 扣在雕塑头顶（bank 缩放后头顶 y≈0.74），稍往后靠
	_hat.rotation = Vector3(-0.12, 0.0, 0.16) # 牛仔帽要歪一点才有味道
	_hat.scale = Vector3.ONE * 0.92 # 雕塑头比旧程序化猪体小一圈
	parent.add_child(_hat)
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 0.34
	crown_mesh.height = 0.56
	_part(_hat, crown_mesh, leather, Vector3(0.0, 0.16, 0.0), Vector3(1.0, 0.82, 1.0))
	var brim_mesh := CylinderMesh.new()
	brim_mesh.top_radius = 0.58
	brim_mesh.bottom_radius = 0.58
	brim_mesh.height = 0.055
	brim_mesh.radial_segments = 28
	_part(_hat, brim_mesh, leather, Vector3(0.0, 0.02, 0.0))
	var band_mesh := TorusMesh.new()
	band_mesh.inner_radius = 0.30
	band_mesh.outer_radius = 0.36
	band_mesh.rings = 10
	band_mesh.ring_segments = 24
	var band := _part(_hat, band_mesh, leather_dark, Vector3(0.0, 0.06, 0.0))
	band.rotation.x = PI / 2.0 # 平放，箍在帽冠根部

	# 红三角巾：鼻子下方绕脖子一圈，前头垂一个尖角
	_bandana = Node3D.new()
	_bandana.visible = false
	parent.add_child(_bandana)
	var neck_mesh := TorusMesh.new()
	neck_mesh.inner_radius = 0.78
	neck_mesh.outer_radius = 0.95
	neck_mesh.rings = 12
	neck_mesh.ring_segments = 28
	var neck := _part(_bandana, neck_mesh, fabric, Vector3(0.0, -0.34, 0.10), Vector3(0.82, 0.78, 0.80))
	neck.rotation.x = PI / 2.0 - 0.25 # 平放再前倾，贴着罐体的弧线
	var knot_mesh := CylinderMesh.new()
	knot_mesh.top_radius = 0.0
	knot_mesh.bottom_radius = 0.13
	knot_mesh.height = 0.34
	knot_mesh.radial_segments = 12
	var knot := _part(_bandana, knot_mesh, fabric, Vector3(0.0, -0.52, 0.72), Vector3(0.8, 0.8, 0.5))
	knot.rotation.x = PI # 尖角朝下：三角巾打结后垂下来的那个角

	# 警长星：中心小圆 + 五个小锥体拼出五角星，整体压扁贴在胸口弧面上
	_star = Node3D.new()
	_star.visible = false
	_star.position = Vector3(0.0, -0.30, 0.86)
	_star.rotation.x = -0.42 # 顺着胸口弧度往后仰
	_star.scale = Vector3(0.8, 0.8, 0.32) # 压扁：锥体截面成椭圆，像徽章贴在身上
	parent.add_child(_star)
	var hub_mesh := SphereMesh.new()
	hub_mesh.radius = 0.10
	hub_mesh.height = 0.20
	_part(_star, hub_mesh, star_gold, Vector3.ZERO)
	for i in range(5):
		var a := PI / 2.0 + float(i) * TAU / 5.0 # 第一个角指向正上方
		var spike_mesh := CylinderMesh.new()
		spike_mesh.top_radius = 0.0
		spike_mesh.bottom_radius = 0.055
		spike_mesh.height = 0.24
		spike_mesh.radial_segments = 10
		var spike := _part(_star, spike_mesh, star_gold, Vector3(cos(a) * 0.20, sin(a) * 0.20, 0.0))
		spike.rotation.z = a - PI / 2.0 # 锥轴从 +y 转到该角的方向

## 换一身皮：猪重生时会换种类，重建整只太贵（还要重新生成网格），这里只改材质与整体缩放。
## t 是 balance.json 里 pig_types 的一项（空字典 = 用默认的脏粉釉面陶猪）。
func apply_type(t: Dictionary) -> void:
	_clear_fracture()
	var id := String(t.get("id", "piggy"))
	# 独立雕塑：木纹猪→短圆木猪，默认粉猪→新粉猪，蓝猪/翅膀猪/黑金猪/红翅膀猪→各自自带网格（都自带 UV/五官、保留原色）；
	# 绿猪洗牌用 asset_variant 走主雕塑不换。
	var use_shortlog: bool = id == "wood" and asset_variant != "green"
	var use_pink2: bool = id == "piggy" and asset_variant != "green"
	var use_blue: bool = id == "blue" and asset_variant != "green"
	var use_winged: bool = id == "winged" and asset_variant != "green"
	var use_blackgold: bool = id == "blackgold" and asset_variant != "green"
	var use_redwing: bool = id == "redwing" and asset_variant != "green"
	if use_shortlog:
		_ensure_shortlog()
	if use_pink2:
		_ensure_pink2()
	if use_blue:
		_ensure_blue()
	if use_winged:
		_ensure_winged()
	if use_blackgold:
		_ensure_blackgold()
	if use_redwing:
		_ensure_redwing()
	if _shortlog_bank != null:
		_shortlog_bank.visible = use_shortlog
	if _pink2_bank != null:
		_pink2_bank.visible = use_pink2
	if _blue_bank != null:
		_blue_bank.visible = use_blue
	if _winged_bank != null:
		_winged_bank.visible = use_winged
	if _blackgold_bank != null:
		_blackgold_bank.visible = use_blackgold
	if _redwing_bank != null:
		_redwing_bank.visible = use_redwing
	if _bank_main != null:
		_bank_main.visible = not use_shortlog and not use_pink2 and not use_blue and not use_winged and not use_blackgold and not use_redwing
	for part in _detail_parts: # 投币币/瞳孔等挂在主雕塑上的细节：用独立雕塑时全部隐藏
		part.visible = part.visible and not use_shortlog and not use_pink2 and not use_blue and not use_winged and not use_blackgold and not use_redwing
	_base_color = _color(t, "color", "#f2999b")
	# 玻璃罐的透明度要写进 _base_color：update_visual 每帧都拿 _base_color 覆盖材质颜色，
	# 只改材质的话第一帧之后就被刷回不透明了
	_base_color.a = float(t.get("alpha", 0.42)) if bool(t.get("glass", false)) else 1.0
	_hurt_color = _base_color.darkened(0.28)
	_body_mat.albedo_color = _base_color
	_body_mat.roughness = float(t.get("rough", 0.55))
	_accent_mat.albedo_color = _color(t, "accent", "#e79aa0")
	_eye_mat.albedo_color = _color(t, "eye", "#2f2a29")
	_blush_mat.albedo_color = _color(t, "blush", "#f2a0a4")
	_root3d.scale = Vector3.ONE * float(t.get("scale", 1.0))

	# 贴图猪（粉/木纹/波点）：用户 GLB 自带的烘焙贴图，五官细节都画在图上，
	# 比程序化球精致。albedo_color 保持纯白不染贴图；受击压暗走灰色乘法。
	# 懒加载对应贴图 —— 用到才读，别一次性把四张 albedo 全塞进显存。
	var tex_id := String(t.get("albedo", "")) # 配置可显式指定贴图，缺省按 id 认
	if tex_id == "":
		tex_id = id if (id == "piggy" or id == "wood" or id == "dots" or id == "green" or id == "blue" or id == "winged" or id == "blackgold" or id == "redwing") else ""
	var tex: Texture2D = null
	match tex_id:
		"piggy":
			# 新粉猪走独立雕塑 _pink2_mat（自带贴图），这里保持 _body_mat 无贴图即可；
			# 普通粉猪若因 asset_variant=green 等特殊路径回到主雕塑，则仍用旧粉色贴图。
			if use_pink2:
				# 关键：_pink2_mat 用的是贴图原色，albedo_color 只能乘一层淡粉染色（PINK2_TINT）。
				# update_visual 每帧都会拿 _base_color 覆盖各独立雕塑的 albedo_color，
				# 这里若留着配置里的 #f2999b，粉色贴图就会再乘一层三文鱼粉 —— 整只猪红得发艳。
				_base_color = PINK2_TINT
				_hurt_color = Color(PINK2_TINT.r * 0.72, PINK2_TINT.g * 0.72, PINK2_TINT.b * 0.72)
				if _pink2_mat != null: # 展示模型（解锁弹窗/图鉴）不走 update_visual，这里直接写一次
					_pink2_mat.albedo_color = _base_color
			else:
				if _pink_tex == null:
					_pink_tex = load(PINK_ALBEDO) as Texture2D
				tex = _pink_tex
		"wood":
			if _wood_tex == null:
				_wood_tex = load(WOOD_ALBEDO) as Texture2D
			tex = _wood_tex
		"dots":
			if _dots_tex == null:
				_dots_tex = load(DOTS_ALBEDO) as Texture2D
			tex = _dots_tex
		"green":
			if _green_tex == null:
				_green_tex = load(GREEN_ALBEDO) as Texture2D
			tex = _green_tex
		"blue", "winged", "blackgold", "redwing":
			# 自带贴图的新猪走独立雕塑（_blue_mat/_winged_mat/_blackgold_mat/_redwing_mat），保留模型原色。
			# 这里 _body_mat 保持无贴图；_base_color 给白，update_visual 只做受击压暗/闪白。
			_base_color = Color.WHITE
			_hurt_color = Color(0.72, 0.72, 0.72)
			for part in _detail_parts:
				part.visible = false
	if tex != null:
		_body_mat.albedo_texture = tex
		_body_mat.vertex_color_use_as_albedo = false
		_base_color = Color.WHITE
		_hurt_color = Color(0.72, 0.72, 0.72)
		_body_mat.albedo_color = Color.WHITE
		for part in _detail_parts: # 贴图已有五官，程序化瞳孔/鼻孔球不能叠加
			part.visible = false
	elif bool(t.get("striped", false)): # 搪瓷条纹烘在顶点色里
		# 顶点色已带真实条纹色（奶油白/青灰），albedo 用纯白让顶点色原样显示；
		# 受击压暗走 albedo 乘法：白色=不改变条纹，变灰=整猪跟着变暗
		_base_color = Color.WHITE
		_hurt_color = Color(0.72, 0.72, 0.72)
		_body_mat.vertex_color_use_as_albedo = true
		_body_mat.albedo_texture = null
		_body_mat.albedo_color = Color.WHITE
		for part in _detail_parts:
			part.visible = true
	else:
		_body_mat.vertex_color_use_as_albedo = false
		_body_mat.albedo_texture = null # 纯色换皮：贴图是粉色烘焙的，不能让金猪/黑猪染上粉
		_body_mat.albedo_color = _base_color
		for part in _detail_parts:
			part.visible = true

	if bool(t.get("glass", false)):
		_glassify(_body_mat, float(t.get("alpha", 0.42)))
	else:
		_body_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		_body_mat.albedo_color.a = 1.0
		_body_mat.metallic_specular = 0.3
		_body_mat.clearcoat = 0.25
		_body_mat.clearcoat_roughness = 0.6
		_body_mat.rim = 0.08
	if _inner != null:
		_inner.visible = bool(t.get("glass", false))
	if _coin != null:
		_coin.visible = id != "debt" and not bool(t.get("hat", false)) # 催债猪不插币；牛仔帽会盖住投币口
	if _hat != null:
		_hat.visible = bool(t.get("hat", false))
	if _bandana != null:
		_bandana.visible = bool(t.get("bandana", false))
	if _star != null:
		_star.visible = bool(t.get("star", false))

	# 转盘金猪：金色低粗糙度 + 自发光，和普通陶瓷猪一眼区分（视口复用时也要能关掉）
	if bool(t.get("glow", false)):
		_body_mat.emission_enabled = true
		_body_mat.emission = Color("#a87c14")
		_body_mat.emission_energy_multiplier = 1.1
		_body_mat.metallic = 0.45
		_body_mat.roughness = 0.3
		_body_mat.rim = 0.32
		_body_mat.rim_tint = 0.3
	else:
		_body_mat.emission_enabled = false
		_body_mat.metallic = 0.0


func _color(t: Dictionary, key: String, fallback: String) -> Color:
	var raw: Variant = t.get(key, fallback) # 不能用 := 推断：Dictionary.get 返回 Variant，会被当成警告（本项目警告即错误）
	return Color(String(raw)) if typeof(raw) != TYPE_COLOR else raw


## 每帧刷新：走路弹跳、呼吸起伏、受伤变色、被打闪白、朝向随游走速度偏转
func update_visual(pig: Dictionary, elapsed: float) -> void:
	var seed_v := float(pig.seed)
	var vel: Vector2 = pig.velocity
	var speed := vel.length()
	# 走路弹跳：与贴图猪同款 hop_phase 正弦；权重随速度趋零，站定时稳稳贴桌不悬空。
	# 视口正交相机 size=2.9、纹理 192px、主场景绘制边长≈120px ⇒ 1 世界单位≈41px 屏幕；
	# 之前的 0.13 只有约 5px，肉眼几乎看不出跳，这里按老贴图猪的 20~28px 抬升重算。
	var hop_k := clampf(speed / 60.0, 0.0, 1.0)
	var bounce := absf(sin(float(pig.get("hop_phase", 0.0)))) * hop_k
	# 受击大跳：pig.hop 是 0.24s 倒计时，正弦包络腾空。
	# 主场景 draw_pig 的 3D 路径还会再抬 26px*s，这里只补约 10px，避免砸一下飞出画面。
	var hit_hop := float(pig.get("hop", 0.0))
	var lift := bounce * 0.52 + (sin(hit_hop / 0.24 * PI) * 0.24 if hit_hop > 0.0 else 0.0)
	_root3d.position.y = -0.05 + lift
	# 卡通跳法：腾空拉长、落地回弹压扁（呼吸起伏叠加其上）
	var stretch := 1.0 + 0.14 * bounce
	var breath := 1.0 + 0.04 * sin(elapsed * 2.2 + seed_v)
	_body.scale = _body_base_scale * Vector3(2.0 - stretch, breath * stretch, 2.0 - stretch)
	if _shortlog_body != null and _shortlog_bank != null and _shortlog_bank.visible:
		# 新木猪的呼吸/弹跳由 bank 整体做（body 是自带网格，别再叠一次 scale）
		_shortlog_bank.scale = Vector3.ONE * (BANK_SCALE * 0.78) * Vector3(2.0 - stretch, breath * stretch, (2.0 - stretch) * BODY_LENGTH)
	if _pink2_body != null and _pink2_bank != null and _pink2_bank.visible:
		# 新粉猪同理：呼吸/弹跳由 bank 整体缩放
		_pink2_bank.scale = Vector3.ONE * (BANK_SCALE * 0.78) * Vector3(2.0 - stretch, breath * stretch, (2.0 - stretch) * BODY_LENGTH)
	if _blue_body != null and _blue_bank != null and _blue_bank.visible:
		_blue_bank.scale = Vector3.ONE * (BANK_SCALE * 0.78) * Vector3(2.0 - stretch, breath * stretch, (2.0 - stretch) * BODY_LENGTH)
	# 翅膀猪在桌上加宽、加长，保留原来的高度和落桌位置。
	var winged_scale := Vector3(2.0 - stretch, breath * stretch, (2.0 - stretch) * BODY_LENGTH)
	if desk_anchor != null:
		winged_scale *= Vector3(1.25, 1.0, 1.20)
	if _winged_body != null and _winged_bank != null and _winged_bank.visible:
		_winged_bank.scale = winged_scale * (BANK_SCALE * 0.78)
	if _blackgold_body != null and _blackgold_bank != null and _blackgold_bank.visible:
		_blackgold_bank.scale = Vector3.ONE * (BANK_SCALE * 0.78) * Vector3(2.0 - stretch, breath * stretch, (2.0 - stretch) * BODY_LENGTH)
	if _redwing_body != null and _redwing_bank != null and _redwing_bank.visible:
		_redwing_bank.scale = winged_scale * (BANK_SCALE * 0.78)

	var col := _base_color
	var hurt_color := _hurt_color
	if desk_anchor != null:
		var desk_tint := Color.WHITE
		if _blue_bank != null and _blue_bank.visible:
			desk_tint = Color(0.72, 0.85, 1.0)
		elif _blackgold_bank != null and _blackgold_bank.visible:
			desk_tint = Color(0.91, 0.93, 0.97)
		col *= desk_tint
		hurt_color *= desk_tint
	var max_hp: float = float(pig.get("max_hp", 2))
	_update_fracture(pig, max_hp)
	if float(pig.hp) < max_hp: # 挨过锤就暗一号（不能写死 2：金猪是三锤的）
		col = col.lerp(hurt_color, 0.35)
	var flash := float(pig.flash)
	var zap := float(pig.get("zap_t", 0.0))
	if zap > 0.0: # 电击锤连锁：被电流波及的小猪短暂闪蓝
		var zap_color: Color = pig.get("zap_color", Color(0.62, 0.86, 1.0))
		col = col.lerp(zap_color, clampf(zap / 0.45, 0.0, 1.0))
	elif flash > 0.0:
		col = col.lerp(Color.WHITE, clampf(flash / 0.14, 0.0, 1.0))
	_body_mat.albedo_color = col
	if _shortlog_mat != null: # 短圆木猪同样跟随受击压暗/闪白
		_shortlog_mat.albedo_color = col
	if _pink2_mat != null: # 新粉猪跟随受击压暗/闪白
		_pink2_mat.albedo_color = col
	if _blue_mat != null: # 蓝猪跟随受击压暗/闪白
		_blue_mat.albedo_color = col
	if _winged_mat != null: # 翅膀猪跟随受击压暗/闪白
		_winged_mat.albedo_color = col
	if _blackgold_mat != null: # 黑金猪跟随受击压暗/闪白
		_blackgold_mat.albedo_color = col
	if _redwing_mat != null: # 红翅膀猪跟随受击压暗/闪白
		_redwing_mat.albedo_color = col
	if _body_mat.emission_enabled: # 金猪自发光持续明暗闪烁
		_body_mat.emission_energy_multiplier = 0.8 + 0.5 * (0.5 + 0.5 * sin(elapsed * 5.0 + seed_v))

	_root3d.rotation.y = clampf(vel.x / 160.0, -0.45, 0.45) + 0.12 * sin(elapsed * 1.6 + seed_v)
	_root3d.rotation.x = -0.05 + clampf(vel.y / 260.0, -0.12, 0.12)

var desk_anchor: Node3D

func place_on_desk(desk: Desk3D, pixel: Vector2, unit: float, squash: Vector2, lift := 0.0) -> void:
	if desk_anchor == null:
		desk_anchor = Node3D.new()
		desk.add_child(desk_anchor)
		_root3d.reparent(desk_anchor, false)
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		tree_exiting.connect(desk_anchor.queue_free)
	desk_anchor.visible = true
	desk_anchor.scale = Vector3(squash.x, squash.y, squash.y) * unit
	var center_y := desk._surface_y() + 0.82 * unit * _root3d.scale.y * squash.y
	desk_anchor.position = desk.at_height(pixel, center_y + lift)

var _fractured_mesh: MeshInstance3D
var _fracture: ShaderMaterial

func _clear_fracture() -> void:
	if _fractured_mesh != null:
		_fractured_mesh.material_overlay = null
		_fractured_mesh = null

func _update_fracture(pig: Dictionary, maximum: float) -> void:
	var hp := float(pig.hp)
	if hp <= 0.0 or hp >= maximum:
		_clear_fracture()
		return
	if _fractured_mesh == null:
		# Only the visible sculpture, never its accessories or shop preview.
		for mesh: MeshInstance3D in [_pink2_body, _shortlog_body, _blue_body, _winged_body, _blackgold_body, _redwing_body, _body]:
			if mesh != null and mesh.get_parent().visible:
				_fractured_mesh = mesh
				break
		if _fractured_mesh == null:
			return
		if _fracture == null:
			_fracture = ShaderMaterial.new()
			_fracture.shader = preload("res://scripts/pig_fracture.gdshader")
		var bounds := _fractured_mesh.get_aabb()
		_fracture.set_shader_parameter("center", bounds.get_center())
		_fracture.set_shader_parameter("half_size", bounds.size * 0.5)
		_fracture.set_shader_parameter("pattern", fposmod(float(pig.seed)*2.37, 17.0))
		_fracture.set_shader_parameter("impact", pig.get("crack_origin", Vector2.ZERO))
		_fractured_mesh.material_overlay = _fracture
	_fracture.set_shader_parameter("damage", 1.0 - hp / maximum)
