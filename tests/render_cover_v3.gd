extends SceneTree

## 封面主视觉渲染 v3（参考图：近距离粉猪 + 金币堆 + 大铁锤 + 暖阳木桌，图标级构图）。
## 全部用游戏自己的真实素材（pig_pink2 模型、coin_gold_hi、hammer_grip 手锤去掉手、程序化木桌）。
## 运行：godot --path . --script res://tests/render_cover_v3.gd （不要加 --headless）
## 输出：raw -> E:/game/tmp_workspace/cover_v3_raw.png；后期 -> cover_v3_final.png（1280x800）

const RAW_OUT := "E:/game/tmp_workspace/cover_v3_raw.png"
const FINAL_OUT := "E:/game/tmp_workspace/cover_v3_final.png"
const Pig3D := preload("res://scripts/pig3d.gd")

var vp: SubViewport
var cam: Camera3D
var wood_tex: ImageTexture
var gold_mat: StandardMaterial3D
var spark_tex: ImageTexture


## 卡通金币贴图：把写实旧币浮雕重映射成干净的糖果金渐变（暗部琥珀橙 → 亮部奶油黄），保留浮雕层次
func make_cartoon_coin_texture() -> ImageTexture:
	var src: Texture2D = load("res://assets/models/coin_gold_hi_albedo.png")
	var img := src.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var w := img.get_width()
	var h := img.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGB8)
	var dk := Color(0.78, 0.34, 0.04)
	var mid := Color(0.96, 0.60, 0.09)
	var hi := Color(1.0, 0.86, 0.38)
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			var l := clampf(c.r * 0.42 + c.g * 0.46 + c.b * 0.12, 0.0, 1.0)
			l = smoothstep(0.10, 0.84, l)
			var col := dk.lerp(mid, clampf(l * 1.55, 0.0, 1.0))
			col = col.lerp(hi, clampf((l - 0.55) * 2.1, 0.0, 1.0))
			out.set_pixel(x, y, col)
	return ImageTexture.create_from_image(out)


## 四角星高光贴图（卡通闪光）
func make_spark_texture() -> ImageTexture:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var u := (float(x) + 0.5 - float(s) * 0.5) / (float(s) * 0.5)
			var v := (float(y) + 0.5 - float(s) * 0.5) / (float(s) * 0.5)
			var core := exp(-(u * u + v * v) * 24.0)
			var hb := exp(-(v * v) * 150.0) * exp(-absf(u) * 4.0)
			var vb := exp(-(u * u) * 150.0) * exp(-absf(v) * 4.0)
			var d1 := (u + v) * 0.7071
			var d2 := (u - v) * 0.7071
			var db := (exp(-(d1 * d1) * 190.0) * exp(-absf(d2) * 9.0) + exp(-(d2 * d2) * 190.0) * exp(-absf(d1) * 9.0)) * 0.45
			var a := clampf(core * 1.1 + hb + vb + db, 0.0, 1.0)
			var col := Color(1.0, 0.98, 0.88).lerp(Color(1.0, 0.82, 0.42), clampf((1.0 - core) * 0.72, 0.0, 1.0))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)


## 卡通粉猪贴图：把写实皮肤的灰粉/污渍重映射成干净的樱花粉渐变（保留深色眉眼/鼻孔描线）
func make_cartoon_pig_texture() -> ImageTexture:
	var src: Texture2D = load("res://assets/models/pig_pink2_albedo.webp")
	var img := src.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	# 4K 贴图缩到 1024 足够封面距离用，逐像素重上色才跑得动
	img.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	var w := img.get_width()
	var h := img.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGB8)
	var deep := Color(0.82, 0.34, 0.45)   # 暗部玫瑰粉
	var mid := Color(1.0, 0.66, 0.74)    # 主色樱花粉
	var lite := Color(1.0, 0.89, 0.91)   # 亮部奶油粉
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			var l := clampf(c.r * 0.35 + c.g * 0.45 + c.b * 0.20, 0.0, 1.0)
			# 眉眼 / 鼻孔这些深色五官原样保留
			if l < 0.16:
				out.set_pixel(x, y, c)
				continue
			var t := smoothstep(0.16, 0.92, l)
			var col := deep.lerp(mid, clampf(t * 1.55, 0.0, 1.0))
			col = col.lerp(lite, clampf((t - 0.55) * 1.9, 0.0, 1.0))
			out.set_pixel(x, y, col)
	return ImageTexture.create_from_image(out)


func _initialize() -> void:
	run.call_deferred()


## 暖色木纹：木板沿 X 方向铺，清晰年轮条纹 + 板缝阴影 + 高光带
func make_wood_texture(size: int = 1024) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var grain := FastNoiseLite.new()
	grain.noise_type = FastNoiseLite.TYPE_SIMPLEX
	grain.frequency = 0.008
	var fine := FastNoiseLite.new()
	fine.noise_type = FastNoiseLite.TYPE_VALUE
	fine.frequency = 0.05
	var base := Color("#5f3d22")
	var dark := Color("#2a170d")
	var light := Color("#8f6238")
	var plank_h := 128.0 * float(size) / 1024.0
	for y in range(size):
		var plank := int(float(y) / plank_h)
		var local_y := int(float(y) - float(plank) * plank_h)
		var seam := local_y < 4
		var near_seam := local_y < 10 or local_y > int(plank_h) - 6
		for x in range(size):
			# 拉长的木纹：x 方向频率低、y 方向频率高
			var n := grain.get_noise_2d(float(x) * 0.035 + float(plank) * 37.0, float(y) * 1.6) * 0.5 + 0.5
			var n2 := fine.get_noise_2d(float(x) * 0.06, float(y) * 0.55) * 0.5 + 0.5
			var rings := sin(float(y) * 0.22 + n * 5.0 + float(plank) * 13.0) * 0.5 + 0.5
			var t := clampf(n * 0.55 + n2 * 0.25 + rings * 0.28 - 0.14, 0.0, 1.0)
			var c := dark.lerp(base, clampf(t * 1.6, 0.0, 1.0))
			c = c.lerp(light, clampf((n2 - 0.56) * 1.6, 0.0, 1.0) * 0.55)
			var row_tone := 0.90 + 0.10 * float((plank * 41) % 5) / 4.0
			c = Color(c.r * row_tone, c.g * row_tone, c.b * row_tone)
			if seam:
				c = Color("#170c06")
			elif near_seam:
				c = c.darkened(0.12)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func aabb_of(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for vi in node.find_children("*", "VisualInstance3D", true, false):
		var inst := vi as VisualInstance3D
		if inst == null or not inst.visible:
			continue
		var b: AABB = inst.global_transform * inst.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func load_pig(id: String) -> Node3D:
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
	for t in cfg.get("pig_types", []):
		if String(t.get("id", "")) == id:
			return Pig3D.make_display_model(t)
	return null


## 摆到桌面：脚底落在 y=0，水平中心放到 (x, z)
func place_pig(node: Node3D, x: float, z: float, scl: float, yaw_deg: float) -> void:
	if node.get_parent() == null:
		vp.add_child(node)
	node.scale = Vector3.ONE * scl
	node.rotation_degrees = Vector3(0, yaw_deg, 0)
	var box := aabb_of(node)
	var c := box.get_center()
	node.position += Vector3(x - c.x, -box.position.y, z - c.z)


## 一枚金币：保留 glb 自带的 PBR 金属贴图（金面 + 浮雕）
func add_coin(pos: Vector3, scl: float, rot_deg: Vector3, spin_seed: int = 0) -> Node3D:
	var packed: PackedScene = load("res://assets/models/coin_gold_hi.glb")
	var c := packed.instantiate() as Node3D
	vp.add_child(c)
	c.scale = Vector3.ONE * scl
	c.position = pos
	# 金币模型平躺在 XY 平面（厚度在 Z）：平放桌面 = 绕 X 转 -90°
	c.rotation_degrees = Vector3(-90.0 + rot_deg.x, float(spin_seed) * 37.0 + rot_deg.y, rot_deg.z)
	for vi in c.find_children("*", "MeshInstance3D", true, false):
		var mi := vi as MeshInstance3D
		mi.material_override = gold_mat
	return c


const COIN_SCALE := 0.27
const COIN_THICK := 0.075


## 卡通星芒高光（billboard 叠加）
func add_spark(pos: Vector3, size: float, bright: float = 1.0) -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	q.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = spark_tex
	mat.albedo_color = Color(1.0, 0.96, 0.84, 0.95 * bright)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	q.material_override = mat
	q.position = pos
	vp.add_child(q)

## 一摞平放的金币（略微错位，不是完美圆柱）
func add_coin_stack(x: float, z: float, count: int, wobble: float = 0.035) -> void:
	for k in range(count):
		var jx := sin(float(k) * 1.9 + x * 5.0) * wobble * 0.22
		var jz := cos(float(k) * 1.3 + z * 4.0) * wobble * 0.22
		var y := COIN_THICK * float(k) + 0.012
		add_coin(Vector3(x + jx, y, z + jz), COIN_SCALE * (0.985 + 0.03 * sin(float(k) * 1.9 + x)),
			Vector3(sin(float(k) * 1.1) * 0.5, 0.0, cos(float(k) * 1.7) * 0.5), k + int(x * 10.0))


## 把 hammer_grip.glb 里的手（Skin 面）去掉，只留锤子；锤头换成亮银钢、柄换成木纹
func add_hammer(scale_f: float, handle_to_head: Vector3, head_world: Vector3) -> Node3D:
	var packed: PackedScene = load("res://assets/models/hammer_grip.glb")
	var src := packed.instantiate() as Node3D
	var holder := Node3D.new()
	vp.add_child(holder)
	holder.scale = Vector3.ONE * scale_f
	# 模型自身：锤柄在本地 -Y，锤头在本地 +Y；把本地 +Y 对准 handle_to_head
	var yaxis := handle_to_head.normalized()
	var xaxis := yaxis.cross(Vector3(0, 0, 1))
	if xaxis.length() < 0.01:
		xaxis = Vector3.RIGHT
	xaxis = xaxis.normalized()
	var zaxis := xaxis.cross(yaxis).normalized()
	xaxis = yaxis.cross(zaxis).normalized()
	var basis := Basis(xaxis, yaxis, zaxis)
	holder.basis = basis
	# 模型里锤头中心大约在本地 (-0.13, 0.66, 0)
	var local_head := Vector3(-0.13, 0.66, 0.0)
	holder.position = head_world - basis * local_head * scale_f

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.62, 0.66, 0.74)
	steel.metallic = 0.72
	steel.roughness = 0.30
	steel.metallic_specular = 0.82
	steel.emission_enabled = true
	steel.emission = Color(0.09, 0.10, 0.12)
	steel.emission_energy_multiplier = 0.22
	var handle_mat := StandardMaterial3D.new()
	handle_mat.albedo_texture = wood_tex
	handle_mat.albedo_color = Color(0.95, 0.82, 0.66)
	handle_mat.roughness = 0.52
	handle_mat.uv1_scale = Vector3(4.0, 1.0, 1.0)

	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var src_mi := mi as MeshInstance3D
		var mesh: Mesh = src_mi.mesh
		var out := ArrayMesh.new()
		for s in range(mesh.get_surface_count()):
			var sname: String = String(mesh.surface_get_name(s))
			if sname == "Skin":
				continue # 丢掉握锤的手
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
			var idx := out.get_surface_count() - 1
			out.surface_set_material(idx, steel if sname == "Navy" else handle_mat)
		src_mi.mesh = out
		src_mi.material_override = null
		if src_mi.get_parent() != null:
			src_mi.get_parent().remove_child(src_mi)
		holder.add_child(src_mi)
	src.free()
	return holder


func setup_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	# 反射用暖色天空（金属金币/钢锤靠它出高光），镜头看到的是后面的暗墙
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.12, 0.06)
	sky_mat.sky_horizon_color = Color(1.0, 0.62, 0.34)
	sky_mat.ground_horizon_color = Color(0.75, 0.42, 0.20)
	sky_mat.ground_bottom_color = Color(0.10, 0.05, 0.02)
	sky_mat.sun_angle_max = 30.0
	sky_mat.sun_curve = 0.15
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.28, 0.22)
	env.ambient_light_energy = 0.44
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_strength = 0.85
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.1
	env_node.environment = env
	vp.add_child(env_node)


func setup_world() -> void:
	# ── 木桌 ──
	wood_tex = make_wood_texture()
	spark_tex = make_spark_texture()
	# 卡通金币：干净饱满的糖果金 + 高光边 + 自身发亮，不再走旧金属的写实脏感
	var coin_tex: Texture2D = make_cartoon_coin_texture()
	gold_mat = StandardMaterial3D.new()
	gold_mat.albedo_texture = coin_tex
	gold_mat.albedo_color = Color(1.0, 0.98, 0.92)
	gold_mat.metallic = 0.78
	gold_mat.roughness = 0.22
	gold_mat.metallic_specular = 0.95
	gold_mat.rim_enabled = true
	gold_mat.rim = 0.55
	gold_mat.rim_tint = 0.75
	gold_mat.emission_enabled = true
	gold_mat.emission_texture = coin_tex
	gold_mat.emission = Color(1.0, 0.78, 0.36)
	gold_mat.emission_energy_multiplier = 0.16
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(140, 140)
	floor_mi.mesh = plane
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = wood_tex
	wood.roughness = 0.56
	wood.metallic_specular = 0.38
	wood.albedo_color = Color(0.95, 0.90, 0.84)
	wood.uv1_scale = Vector3(7, 7, 1)
	floor_mi.material_override = wood
	vp.add_child(floor_mi)

	# ── 背景暗墙（挡住天空，只当反射源） ──
	var wall := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(80, 40)
	wall.mesh = qm
	var wall_mat := StandardMaterial3D.new()
	wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall_mat.albedo_color = Color(0.30, 0.15, 0.075)
	wall.material_override = wall_mat
	wall.position = Vector3(0, 14, -14.0)
	vp.add_child(wall)

	# ── 灯光：左前上方暖阳主光 + 左后暖色轮廓光 + 右前冷补光 ──
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.82, 0.60)
	sun.light_energy = 1.32
	sun.shadow_enabled = true
	sun.shadow_blur = 2.4
	sun.directional_shadow_max_distance = 28.0
	sun.light_specular = 0.9
	vp.add_child(sun)
	sun.look_at_from_position(Vector3(-3.8, 5.4, 3.2), Vector3(0.4, 0.8, 0.3), Vector3.UP)

	var pool := OmniLight3D.new()
	pool.position = Vector3(-2.1, 1.3, 1.2)
	pool.light_color = Color(1.0, 0.62, 0.34)
	pool.light_energy = 0.72
	pool.omni_range = 7.0
	pool.omni_attenuation = 1.35
	pool.light_specular = 0.35
	vp.add_child(pool)

	var rim := SpotLight3D.new()
	rim.position = Vector3(-1.6, 4.4, -4.0)
	rim.light_color = Color(1.0, 0.74, 0.48)
	rim.light_energy = 3.2
	rim.spot_range = 20.0
	rim.spot_angle = 44.0
	rim.shadow_enabled = false
	vp.add_child(rim)
	rim.look_at_from_position(rim.position, Vector3(0.7, 1.2, 0.3), Vector3.UP)

	var fill := OmniLight3D.new()
	fill.position = Vector3(3.2, 2.4, 4.0)
	fill.light_color = Color(1.0, 0.86, 0.76)
	fill.light_energy = 0.70
	fill.omni_range = 15.0
	fill.light_specular = 0.35
	vp.add_child(fill)

	# 右后柔粉轮廓光：把猪暗面边缘提成玫瑰色，避免阴影发灰紫
	var back := OmniLight3D.new()
	back.position = Vector3(2.4, 2.6, -3.2)
	back.light_color = Color(1.0, 0.64, 0.74)
	back.light_energy = 1.35
	back.omni_range = 9.0
	back.omni_attenuation = 1.2
	back.light_specular = 0.45
	vp.add_child(back)

	# ── 后排金币山（猪身后堆成一整座，高过猪背，像参考图那样压住画面） ──
	add_coin_stack(-0.24, -0.78, 11)
	add_coin_stack(0.10, -0.94, 20)
	add_coin_stack(0.46, -1.10, 31)
	add_coin_stack(0.84, -0.98, 25)
	add_coin_stack(1.20, -0.78, 17)
	add_coin_stack(1.50, -0.94, 12)
	add_coin_stack(1.78, -0.52, 8)
	add_coin_stack(0.28, -0.60, 10)
	add_coin_stack(0.74, -0.58, 13)
	add_coin_stack(1.16, -0.42, 7)
	# 塔顶扇形散开的几枚币（像刚被砸得飞起来）
	add_coin(Vector3(0.30, COIN_THICK * 31 + 0.16, -1.10), COIN_SCALE, Vector3(-58, 12, 22), 3)
	add_coin(Vector3(0.72, COIN_THICK * 30 + 0.22, -1.04), COIN_SCALE * 0.97, Vector3(34, -20, -46), 7)
	add_coin(Vector3(0.50, COIN_THICK * 33 + 0.30, -1.06), COIN_SCALE * 0.94, Vector3(-24, 40, 52), 15)

	# ── 主视觉：大粉猪近距离面向镜头（偏右，左边留标题黑区） ──
	# 卡通潮玩质感：奶油樱花粉 + 半自发光去灰 + 柔和高光 + 轮廓光 + 次表面红润感
	var hero := load_pig("piggy")
	var pink_tex: ImageTexture = make_cartoon_pig_texture()
	for vi in hero.find_children("*", "MeshInstance3D", true, false):
		var pmi := vi as MeshInstance3D
		for si in range(pmi.mesh.get_surface_count()):
			var pm := pmi.get_active_material(si)
			if pm is StandardMaterial3D:
				var pmm := (pm as StandardMaterial3D).duplicate() as StandardMaterial3D
				if pmm.albedo_texture != null:
					pmm.albedo_texture = pink_tex
					pmm.albedo_color = Color(1.0, 1.0, 1.0)
					pmm.roughness = 0.30
					pmm.metallic_specular = 0.60
					pmm.rim_enabled = true
					pmm.rim = 0.50
					pmm.rim_tint = 0.60
					pmm.clearcoat_enabled = true
					pmm.clearcoat = 0.42
					pmm.clearcoat_roughness = 0.22
					pmm.subsurf_scatter_enabled = true
					pmm.subsurf_scatter_strength = 0.45
					pmm.emission_enabled = true
					pmm.emission_texture = pink_tex
					pmm.emission = Color(1.0, 0.78, 0.82)
					pmm.emission_energy_multiplier = 0.18
				pmi.set_surface_override_material(si, pmm)
	place_pig(hero, 0.66, 0.82, 0.94, -24.0)

	# ── 散落桌面的金币 ──
	add_coin(Vector3(1.45, 0.034, 1.12), COIN_SCALE * 1.05, Vector3(0, 0, 0), 1)
	add_coin(Vector3(1.92, 0.034, 0.56), COIN_SCALE * 1.05, Vector3(0, 0, 0), 2)
	add_coin(Vector3(0.48, 0.034, 1.56), COIN_SCALE * 1.05, Vector3(0, 0, 0), 4)
	add_coin(Vector3(-0.38, 0.034, 1.18), COIN_SCALE, Vector3(0, 0, 0), 5)
	add_coin(Vector3(1.22, 0.034, 1.72), COIN_SCALE * 1.05, Vector3(0, 0, 0), 6)
	add_coin(Vector3(-0.92, 0.034, 0.60), COIN_SCALE, Vector3(0, 0, 0), 12)
	# 半空的币（砸出来的动感）
	add_coin(Vector3(2.28, 0.68, 0.46), COIN_SCALE, Vector3(28, 30, -55), 9)
	add_coin(Vector3(-0.62, 1.78, -0.45), COIN_SCALE * 0.9, Vector3(55, 20, -25), 11)
	add_coin(Vector3(2.10, 1.36, -0.30), COIN_SCALE, Vector3(-40, 60, 30), 10)

	# ── 大铁锤：锤头在右前，木柄斜伸向画面右下角 ──
	add_hammer(2.42, Vector3(-0.44, 0.30, -0.86), Vector3(1.82, 0.80, 1.18))

	# ── 卡通星芒高光：金币闪 + 锤头反光 ──
	add_spark(Vector3(0.46, COIN_THICK * 31 + 0.34, -1.10), 0.92, 1.0)
	add_spark(Vector3(0.06, COIN_THICK * 20 + 0.22, -0.94), 0.50, 0.8)
	add_spark(Vector3(1.22, COIN_THICK * 17 + 0.34, -0.78), 0.58, 0.85)
	add_spark(Vector3(1.80, 0.78, -0.52), 0.52, 0.8)
	add_spark(Vector3(2.24, 0.72, 0.44), 0.46, 0.75)
	add_spark(Vector3(1.82, 0.98, 1.12), 0.62, 0.8)
	add_spark(Vector3(-0.90, 0.10, 0.60), 0.40, 0.65)

	# ── 相机：略俯视、贴近桌面、近距离 ──
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.1
	cam.far = 150.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(2.88, 3.42, 8.55), Vector3(-0.24, 0.96, 0.08), Vector3.UP)
	cam.current = true


## 后期：景深虚化（背景/前景柔焦）+ 暖调 + 左侧压暗留标题区 + 暗角
func post_process(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	# 快速柔焦：缩小再放大（双线性，两轮）
	var blur := img.duplicate() as Image
	blur.resize(128, 80, Image.INTERPOLATE_BILINEAR)
	blur.resize(480, 300, Image.INTERPOLATE_BILINEAR)
	blur.resize(w, h, Image.INTERPOLATE_BILINEAR)
	var warm_dark := Color(0.060, 0.034, 0.021)
	for y in range(h):
		var ny := float(y) / float(h - 1)
		for x in range(w):
			var nx := float(x) / float(w - 1)
			var c := img.get_pixel(x, y)
			# 焦点区域：粉猪脸 + 金币堆 + 锤头（椭圆，越往外越虚）
			var fx := (nx - 0.61) / 0.36
			var fy := (ny - 0.50) / 0.45
			var fr := sqrt(fx * fx + fy * fy)
			var sharp := 1.0 - smoothstep(0.58, 1.12, fr)
			var b := blur.get_pixel(x, y)
			c = c.lerp(b, (1.0 - sharp) * 0.96)
			# 暖调 + 轻对比 + 提饱和
			var luma := c.r * 0.30 + c.g * 0.59 + c.b * 0.11
			c = Color(
				clampf(luma + (c.r - luma) * 1.06, 0.0, 1.0),
				clampf(luma + (c.g - luma) * 1.06, 0.0, 1.0),
				clampf(luma + (c.b - luma) * 1.06, 0.0, 1.0))
			c = Color(
				clampf((c.r - 0.5) * 1.05 + 0.51, 0.0, 1.0) * 1.00,
				clampf((c.g - 0.5) * 1.05 + 0.50, 0.0, 1.0) * 0.99,
				clampf((c.b - 0.5) * 1.05 + 0.49, 0.0, 1.0) * 0.97)
			# 左侧压暗给标题留黑区（暖棕渐隐，不是死黑）
			var t := clampf((0.44 - nx) / 0.34, 0.0, 1.0)
			var dip := t * t * (3.0 - 2.0 * t)
			c = c.lerp(warm_dark, dip * 0.62)
			c = Color(c.r * lerpf(1.0, 0.34, dip), c.g * lerpf(1.0, 0.34, dip), c.b * lerpf(1.0, 0.34, dip))
			# 上下边轻压 + 暗角
			var ey := clampf(minf(ny, 1.0 - ny) / 0.16, 0.0, 1.0)
			var ef := lerpf(0.80, 1.0, ey * ey)
			var dx := (nx - 0.5) * 2.0
			var dy := (ny - 0.5) * 2.0
			var rr := sqrt(dx * dx + dy * dy)
			var vf := lerpf(1.0, 0.55, clampf((rr - 0.72) / 0.64, 0.0, 1.0))
			img.set_pixel(x, y, Color(clampf(c.r * ef * vf, 0.0, 1.0), clampf(c.g * ef * vf, 0.0, 1.0), clampf(c.b * ef * vf, 0.0, 1.0)))


func run() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(1280, 800)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)

	setup_environment()
	setup_world()

	for i in range(16):
		await process_frame
	var img: Image = vp.get_texture().get_image()
	img.save_png(RAW_OUT)
	print("SAVED RAW ", RAW_OUT)
	post_process(img)
	img.save_png(FINAL_OUT)
	print("SAVED FINAL ", FINAL_OUT)
	quit(0)
