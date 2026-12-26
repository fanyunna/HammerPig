extends SceneTree

## 封面主视觉 v4：参考插画质感 —— 全程序化卡通小猪存钱罐（右侧破口 + 金币溢出）
## 搭配干净的卡通糖果金硬币（车削倒角 + 「¥」浮雕），全部用游戏内可复现的程序化几何体。
## 运行：godot --path . --script res://tests/render_cover_v4.gd （不要加 --headless）
## 输出：RAW -> E:/game/tmp_workspace/cover_v4_raw.png；后期 -> cover_v4_final.png（1280x800）

const RAW_OUT := "E:/game/tmp_workspace/cover_v4_raw.png"
const FINAL_OUT := "E:/game/tmp_workspace/cover_v4_final.png"

const COIN_R := 0.19
const COIN_T := 0.064

var vp: SubViewport
var cam: Camera3D
var wood_tex: ImageTexture
var spark_tex: ImageTexture
var coin_mesh: ArrayMesh
var pig: Node3D
var unit_sphere: SphereMesh

var gold_mat: StandardMaterial3D
var gold_hi_mat: StandardMaterial3D
var pig_pink: StandardMaterial3D
var pig_pink_deep: StandardMaterial3D
var pig_blush: StandardMaterial3D
var pig_dark: StandardMaterial3D
var pig_gloss: StandardMaterial3D
var pig_dark_mat: StandardMaterial3D
var pig_white: StandardMaterial3D
var pig_inside: StandardMaterial3D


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


# ═══════════════════════════════════════════════════════════════
#  卡通硬币（车削倒角 + 干净糖果金 + ¥ 浮雕）
# ═══════════════════════════════════════════════════════════════

func profile_normals(prof: Array) -> Array:
	var out: Array = []
	var n := prof.size()
	for i in range(n):
		var prev: Vector2 = prof[max(i - 1, 0)]
		var next: Vector2 = prof[min(i + 1, n - 1)]
		var t := (next - prev).normalized()
		out.append(Vector2(t.y, -t.x))
	return out


func make_coin_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var segs := 72
	var h := COIN_T * 0.5
	var r := COIN_R
	var bevel := 0.018
	var rim_w := 0.034
	var recess := 0.011
	var prof := [
		Vector2(0.002, -h),
		Vector2(r - rim_w - 0.010, -h),
		Vector2(r - rim_w, -h),
		Vector2(r - bevel, -h),
		Vector2(r, -h + bevel),
		Vector2(r, h - bevel),
		Vector2(r - bevel, h),
		Vector2(r - rim_w, h),
		Vector2(r - rim_w - 0.010, h - recess),
		Vector2(0.002, h - recess),
	]
	var nrm := profile_normals(prof)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(prof.size() - 1):
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		var na: Vector2 = nrm[i]
		var nb: Vector2 = nrm[i + 1]
		for s in range(segs):
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var c0 := cos(a0)
			var s0 := sin(a0)
			var c1 := cos(a1)
			var s1 := sin(a1)
			var p00 := Vector3(c0 * a.x, a.y, s0 * a.x)
			var p01 := Vector3(c1 * a.x, a.y, s1 * a.x)
			var p10 := Vector3(c0 * b.x, b.y, s0 * b.x)
			var p11 := Vector3(c1 * b.x, b.y, s1 * b.x)
			var n00 := Vector3(c0 * na.x, na.y, s0 * na.x).normalized()
			var n01 := Vector3(c1 * na.x, na.y, s1 * na.x).normalized()
			var n10 := Vector3(c0 * nb.x, nb.y, s0 * nb.x).normalized()
			var n11 := Vector3(c1 * nb.x, nb.y, s1 * nb.x).normalized()
			st.set_normal(n00); st.add_vertex(p00)
			st.set_normal(n10); st.add_vertex(p10)
			st.set_normal(n11); st.add_vertex(p11)
			st.set_normal(n00); st.add_vertex(p00)
			st.set_normal(n11); st.add_vertex(p11)
			st.set_normal(n01); st.add_vertex(p01)
	st.commit(mesh)
	mesh.surface_set_material(0, gold_mat)

	# 「¥」浮雕（凸起小条）
	var face_y := h - recess + 0.004
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bars := [
		# [size, position, rot_y_deg]
		[Vector3(0.023, 0.016, 0.088), Vector3(0.0, face_y, 0.024), 0.0],     # 竖
		[Vector3(0.023, 0.016, 0.070), Vector3(-0.025, face_y, -0.030), -38.0], # 左斜
		[Vector3(0.023, 0.016, 0.070), Vector3(0.025, face_y, -0.030), 38.0],   # 右斜
		[Vector3(0.104, 0.016, 0.023), Vector3(0.0, face_y, 0.004), 0.0],       # 横 1
		[Vector3(0.104, 0.016, 0.023), Vector3(0.0, face_y, 0.034), 0.0],       # 横 2
	]
	for b in bars:
		var bm := BoxMesh.new()
		bm.size = b[0]
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(b[2]))), b[1])
		st2.append_from(bm, 0, xf)
	st2.commit(mesh)
	mesh.surface_set_material(1, gold_hi_mat)
	return mesh


## 一枚硬币（平放时顶面朝上；rot_deg 为额外倾斜）
func add_coin(pos: Vector3, scl: float, rot_deg: Vector3, spin_seed: int = 0) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = coin_mesh
	mi.scale = Vector3.ONE * scl
	mi.position = pos
	mi.rotation_degrees = Vector3(rot_deg.x, float(spin_seed) * 37.0 + rot_deg.y, rot_deg.z)
	vp.add_child(mi)
	return mi


func add_coin_stack(x: float, z: float, count: int, wobble: float = 0.035) -> void:
	for k in range(count):
		var jx := sin(float(k) * 1.9 + x * 5.0) * wobble * 0.22
		var jz := cos(float(k) * 1.3 + z * 4.0) * wobble * 0.22
		var y := COIN_T * float(k) + COIN_T * 0.5 + 0.004
		add_coin(Vector3(x + jx, y, z + jz), 0.985 + 0.03 * sin(float(k) * 1.9 + x),
			Vector3(sin(float(k) * 1.1) * 0.5, 0.0, cos(float(k) * 1.7) * 0.5), k + int(x * 10.0))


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


# ═══════════════════════════════════════════════════════════════
#  卡通小猪存钱罐（程序化几何体 + CSG 破口）
# ═══════════════════════════════════════════════════════════════

func pmesh(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func build_pig_materials() -> void:
	pig_pink = StandardMaterial3D.new()
	pig_pink.albedo_color = Color(1.0, 0.47, 0.63)
	pig_pink.roughness = 0.62
	pig_pink.metallic_specular = 0.32
	pig_pink.rim_enabled = true
	pig_pink.rim = 0.38
	pig_pink.rim_tint = 0.55
	pig_pink.emission_enabled = true
	pig_pink.emission = Color(0.50, 0.12, 0.20)
	pig_pink.emission_energy_multiplier = 0.10

	pig_pink_deep = pig_pink.duplicate() as StandardMaterial3D
	pig_pink_deep.albedo_color = Color(0.94, 0.36, 0.53)
	pig_pink_deep.emission = Color(0.42, 0.08, 0.15)
	pig_pink_deep.emission_energy_multiplier = 0.08

	pig_blush = pig_pink.duplicate() as StandardMaterial3D
	pig_blush.albedo_color = Color(1.0, 0.46, 0.58)
	pig_blush.roughness = 0.85
	pig_blush.rim_enabled = false
	pig_blush.emission_energy_multiplier = 0.04

	pig_dark = StandardMaterial3D.new() # 鼻孔
	pig_dark.albedo_color = Color(0.26, 0.08, 0.13)
	pig_dark.roughness = 0.5

	pig_gloss = StandardMaterial3D.new() # 眼睛：亮黑
	pig_gloss.albedo_color = Color(0.08, 0.04, 0.055)
	pig_gloss.roughness = 0.12
	pig_gloss.metallic_specular = 0.9
	pig_gloss.emission_enabled = true
	pig_gloss.emission = Color(0.10, 0.05, 0.06)
	pig_gloss.emission_energy_multiplier = 0.15

	pig_dark_mat = StandardMaterial3D.new() # 眉毛 / 投币口
	pig_dark_mat.albedo_color = Color(0.20, 0.09, 0.12)
	pig_dark_mat.roughness = 0.55

	pig_white = StandardMaterial3D.new()
	pig_white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pig_white.albedo_color = Color(1.0, 0.98, 0.93)

	pig_inside = StandardMaterial3D.new()
	pig_inside.albedo_color = Color(0.36, 0.11, 0.17)
	pig_inside.roughness = 0.95
	pig_inside.cull_mode = BaseMaterial3D.CULL_DISABLED


func build_pig() -> Node3D:
	build_pig_materials()
	var p := Node3D.new()

	# ── 身体：圆润椭球 ──
	pmesh(p, unit_sphere, pig_pink, Vector3(0, 0.86, 0), Vector3.ZERO, Vector3(0.90, 0.74, 0.97))

	# ── 四条短腿 ──
	var leg_mesh := CapsuleMesh.new()
	leg_mesh.radius = 0.155
	leg_mesh.height = 0.42
	leg_mesh.radial_segments = 24
	leg_mesh.rings = 8
	for z in [0.46, -0.42]:
		for x in [-0.44, 0.44]:
			pmesh(p, leg_mesh, pig_pink, Vector3(x, 0.21, z))

	# ── 耳朵（圆润椭球 + 深粉内耳） ──
	for sx in [-1.0, 1.0]:
		var ear := Node3D.new()
		ear.position = Vector3(sx * 0.44, 1.51, 0.10)
		ear.rotation_degrees = Vector3(-10, 0, -sx * 24)
		p.add_child(ear)
		pmesh(ear, unit_sphere, pig_pink, Vector3.ZERO, Vector3.ZERO, Vector3(0.195, 0.24, 0.105))
		pmesh(ear, unit_sphere, pig_pink_deep, Vector3(0.0, -0.01, 0.062), Vector3.ZERO, Vector3(0.120, 0.160, 0.05))

	# ── 鼻子（圆润猪鼻 + 两个深色鼻孔） ──
	pmesh(p, unit_sphere, pig_pink_deep, Vector3(0, 0.71, 0.945), Vector3.ZERO, Vector3(0.31, 0.235, 0.20))
	for sx in [-1.0, 1.0]:
		pmesh(p, unit_sphere, pig_dark, Vector3(sx * 0.105, 0.725, 1.128), Vector3.ZERO, Vector3(0.042, 0.060, 0.022))

	# ── 眼睛（亮黑圆眼 + 白色高光） ──
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.084
	eye_mesh.height = 0.168
	eye_mesh.radial_segments = 32
	eye_mesh.rings = 16
	for sx in [-1.0, 1.0]:
		var ex: float = sx * 0.245
		pmesh(p, eye_mesh, pig_gloss, Vector3(ex, 1.045, 0.885))
		pmesh(p, unit_sphere, pig_white, Vector3(ex - 0.030, 1.079, 0.953), Vector3.ZERO, Vector3(0.027, 0.027, 0.022))

	# ── 怒眉（V 字内低外高） ──
	var brow_mesh := CapsuleMesh.new()
	brow_mesh.radius = 0.029
	brow_mesh.height = 0.24
	brow_mesh.radial_segments = 16
	brow_mesh.rings = 4
	pmesh(p, brow_mesh, pig_dark_mat, Vector3(-0.25, 1.175, 0.862), Vector3(0, 0, 72))
	pmesh(p, brow_mesh, pig_dark_mat, Vector3(0.25, 1.175, 0.862), Vector3(0, 0, -72))

	# ── 投币口 ──
	var slot := BoxMesh.new()
	slot.size = Vector3(0.40, 0.045, 0.075)
	pmesh(p, slot, pig_dark_mat, Vector3(0, 1.598, -0.15), Vector3(-4, 0, 0))

	return p


# ═══════════════════════════════════════════════════════════════
#  场景
# ═══════════════════════════════════════════════════════════════

func setup_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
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
	# ── 材质与共享网格 ──
	unit_sphere = SphereMesh.new()
	unit_sphere.radius = 1.0
	unit_sphere.height = 2.0
	unit_sphere.radial_segments = 48
	unit_sphere.rings = 24

	wood_tex = make_wood_texture()
	spark_tex = make_spark_texture()

	# 糖果金（主币身）
	gold_mat = StandardMaterial3D.new()
	gold_mat.albedo_color = Color(1.0, 0.54, 0.05)
	gold_mat.metallic = 0.38
	gold_mat.roughness = 0.30
	gold_mat.metallic_specular = 0.85
	gold_mat.rim_enabled = true
	gold_mat.rim = 0.32
	gold_mat.rim_tint = 0.8
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(0.55, 0.28, 0.02)
	gold_mat.emission_energy_multiplier = 0.08

	# 高光金（¥ 浮雕）
	gold_hi_mat = StandardMaterial3D.new()
	gold_hi_mat.albedo_color = Color(1.0, 0.80, 0.22)
	gold_hi_mat.metallic = 0.30
	gold_hi_mat.roughness = 0.26
	gold_hi_mat.emission_enabled = true
	gold_hi_mat.emission = Color(0.65, 0.42, 0.08)
	gold_hi_mat.emission_energy_multiplier = 0.08

	coin_mesh = make_coin_mesh()

	# ── 木桌 ──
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

	# ── 背景暗墙 ──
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

	# ── 灯光：左前上方暖阳主光 + 左后暖色轮廓光 + 右前暖补光 + 右后柔粉轮廓光 ──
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

	var back := OmniLight3D.new()
	back.position = Vector3(2.4, 2.6, -3.2)
	back.light_color = Color(1.0, 0.64, 0.74)
	back.light_energy = 1.35
	back.omni_range = 9.0
	back.omni_attenuation = 1.2
	back.light_specular = 0.45
	vp.add_child(back)

	# ── 后排金币山（猪身后） ──
	add_coin_stack(-0.28, -0.82, 8)
	add_coin_stack(0.08, -0.98, 15)
	add_coin_stack(0.46, -1.14, 23)
	add_coin_stack(0.86, -1.00, 18)
	add_coin_stack(1.24, -0.80, 13)
	add_coin_stack(1.56, -0.96, 9)
	add_coin_stack(1.86, -0.52, 6)
	add_coin_stack(0.26, -0.62, 7)
	add_coin_stack(0.76, -0.60, 10)
	add_coin_stack(1.20, -0.42, 5)
	# 塔顶散开的几枚币
	add_coin(Vector3(0.30, COIN_T * 23 + 0.14, -1.14), 0.98, Vector3(-58, 12, 22), 3)
	add_coin(Vector3(0.72, COIN_T * 22 + 0.20, -1.08), 0.95, Vector3(34, -20, -46), 7)
	add_coin(Vector3(0.50, COIN_T * 25 + 0.28, -1.10), 0.92, Vector3(-24, 40, 52), 15)

	# ── 主视觉：卡通小猪存钱罐 ──
	pig = build_pig()
	vp.add_child(pig)
	pig.position = Vector3(0.62, 0.0, 0.80)
	pig.rotation_degrees = Vector3(0, -24, 0)
	pig.scale = Vector3.ONE * 0.94

	# ── 散落桌面的金币 ──
	var rest_y := COIN_T * 0.5 + 0.004
	add_coin(Vector3(1.45, rest_y, 1.12), 0.98, Vector3(0, 0, 0), 1)
	add_coin(Vector3(1.92, rest_y, 0.56), 0.98, Vector3(0, 0, 0), 2)
	add_coin(Vector3(0.48, rest_y, 1.56), 0.98, Vector3(0, 0, 0), 4)
	add_coin(Vector3(-0.38, rest_y, 1.18), 0.94, Vector3(0, 0, 0), 5)
	add_coin(Vector3(1.22, rest_y, 1.72), 0.98, Vector3(0, 0, 0), 6)
	add_coin(Vector3(-0.92, rest_y, 0.60), 0.94, Vector3(0, 0, 0), 12)
	add_coin(Vector3(1.98, rest_y + 0.004, 0.10), 0.98, Vector3(0, 0, 0), 16)
	add_coin(Vector3(1.56, rest_y + 0.004, 0.26), 0.94, Vector3(0, 0, 0), 17)
	add_coin(Vector3(2.22, rest_y + 0.004, 0.96), 0.96, Vector3(0, 0, 0), 18)
	add_coin(Vector3(1.60, 0.20, -0.36), 0.95, Vector3(0, 30, 68), 21)
	# 半空的币（砸出来的动感）
	add_coin(Vector3(2.28, 0.68, 0.46), 0.95, Vector3(28, 30, -55), 9)
	add_coin(Vector3(-0.62, 1.78, -0.45), 0.90, Vector3(55, 20, -25), 11)
	add_coin(Vector3(2.10, 1.36, -0.30), 0.95, Vector3(-40, 60, 30), 10)

	# ── 大铁锤（复用 hammer_grip 模型去掉手，保留金属头 + 木柄） ──
	add_hammer(2.42, Vector3(-0.44, 0.30, -0.86), Vector3(1.82, 0.80, 1.18))

	# ── 卡通星芒高光 ──
	add_spark(Vector3(0.46, COIN_T * 23 + 0.24, -1.14), 0.80, 1.0)
	add_spark(Vector3(0.08, COIN_T * 15 + 0.16, -0.98), 0.44, 0.8)
	add_spark(Vector3(1.24, COIN_T * 13 + 0.22, -0.80), 0.50, 0.85)
	add_spark(Vector3(1.86, 0.56, -0.52), 0.44, 0.8)
	add_spark(Vector3(2.24, 0.72, 0.44), 0.42, 0.75)
	add_spark(Vector3(1.82, 0.98, 1.12), 0.58, 0.8)
	add_spark(Vector3(-0.90, 0.10, 0.60), 0.38, 0.65)

	# ── 相机 ──
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.1
	cam.far = 150.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(2.88, 3.42, 8.55), Vector3(-0.24, 0.96, 0.08), Vector3.UP)
	cam.current = true


## 把 hammer_grip.glb 里的手去掉只留锤子；锤头亮银钢、柄木纹
func add_hammer(scale_f: float, handle_to_head: Vector3, head_world: Vector3) -> Node3D:
	var packed: PackedScene = load("res://assets/models/hammer_grip.glb")
	var src := packed.instantiate() as Node3D
	var holder := Node3D.new()
	vp.add_child(holder)
	holder.scale = Vector3.ONE * scale_f
	var yaxis := handle_to_head.normalized()
	var xaxis := yaxis.cross(Vector3(0, 0, 1))
	if xaxis.length() < 0.01:
		xaxis = Vector3.RIGHT
	xaxis = xaxis.normalized()
	var zaxis := xaxis.cross(yaxis).normalized()
	xaxis = yaxis.cross(zaxis).normalized()
	var basis := Basis(xaxis, yaxis, zaxis)
	holder.basis = basis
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
				continue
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


## 后期：景深虚化（背景/前景柔焦）+ 暖调 + 左侧压暗留标题区 + 暗角
func post_process(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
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
			var fx := (nx - 0.61) / 0.36
			var fy := (ny - 0.50) / 0.45
			var fr := sqrt(fx * fx + fy * fy)
			var sharp := 1.0 - smoothstep(0.58, 1.12, fr)
			var b := blur.get_pixel(x, y)
			c = c.lerp(b, (1.0 - sharp) * 0.96)
			var luma := c.r * 0.30 + c.g * 0.59 + c.b * 0.11
			c = Color(
				clampf(luma + (c.r - luma) * 1.06, 0.0, 1.0),
				clampf(luma + (c.g - luma) * 1.06, 0.0, 1.0),
				clampf(luma + (c.b - luma) * 1.06, 0.0, 1.0))
			c = Color(
				clampf((c.r - 0.5) * 1.05 + 0.51, 0.0, 1.0) * 1.00,
				clampf((c.g - 0.5) * 1.05 + 0.50, 0.0, 1.0) * 0.99,
				clampf((c.b - 0.5) * 1.05 + 0.49, 0.0, 1.0) * 0.97)
			var t := clampf((0.44 - nx) / 0.34, 0.0, 1.0)
			var dip := t * t * (3.0 - 2.0 * t)
			c = c.lerp(warm_dark, dip * 0.62)
			c = Color(c.r * lerpf(1.0, 0.34, dip), c.g * lerpf(1.0, 0.34, dip), c.b * lerpf(1.0, 0.34, dip))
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
