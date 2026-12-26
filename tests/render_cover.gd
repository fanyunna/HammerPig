extends SceneTree

## 封面主视觉渲染 v2：全部使用游戏自己的真实素材（粉猪/木纹猪/黑金猪模型、
## hammer_grip 手锤、coin_gold_hi 金币、billpaper 账单纸），在离屏 3D 场景里
## 摆拍成 1280x800 的封面底图；最后叠左侧暗场 + 四角暗角，给标题留位置。
## 运行：godot --path . --script res://tests/render_cover.gd （不要加 --headless）

const OUT_V2 := "E:/game/tmp_workspace/cover_v2.png"

var vp: SubViewport
var cam: Camera3D


func _initialize() -> void:
	run.call_deferred()


func make_wood_texture() -> ImageTexture:
	var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
	var grain := FastNoiseLite.new()
	grain.noise_type = FastNoiseLite.TYPE_SIMPLEX
	grain.frequency = 0.012
	var base := Color("#3a2517")
	var dark := Color("#24150d")
	var light := Color("#4d321f")
	for y in range(512):
		var plank := int(y / 128.0)
		var local_y := y % 128
		var seam := local_y < 3
		for x in range(512):
			var n := grain.get_noise_2d(float(x) * 0.16, float(y) * 1.35) * 0.5 + 0.5
			var n2 := grain.get_noise_2d(float(x) * 0.9, float(y) * 0.25) * 0.5 + 0.5
			var c := base.lerp(dark, clampf(n * 0.85 + n2 * 0.25 - 0.15, 0.0, 1.0))
			c = c.lerp(light, clampf(n2 - 0.62, 0.0, 1.0) * 0.7)
			var row_tone := 0.92 + 0.08 * float((plank * 37) % 5) / 4.0
			c = Color(c.r * row_tone, c.g * row_tone, c.b * row_tone)
			if seam:
				c = Color("#170d08")
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func aabb_of(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for vi in node.find_children("*", "VisualInstance3D", true, false):
		var inst := vi as VisualInstance3D
		if inst == null:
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


func place_on_floor(node: Node3D, x: float, z: float, scl: float, yaw_deg: float) -> void:
	if node.get_parent() == null:
		vp.add_child(node)
	node.scale = Vector3.ONE * scl
	node.rotation_degrees = Vector3(0, yaw_deg, 0)
	var box := aabb_of(node)
	var c := box.get_center()
	node.position += Vector3(x - c.x, -box.position.y, z - c.z)


func add_coin(pos: Vector3, scl: float, rot: Vector3) -> Node3D:
	var packed: PackedScene = load("res://assets/models/coin_gold_hi.glb")
	var c := packed.instantiate() as Node3D
	vp.add_child(c)
	c.scale = Vector3.ONE * scl
	c.position = pos
	c.rotation_degrees = rot
	for vi in c.find_children("*", "MeshInstance3D", true, false):
		var mi := vi as MeshInstance3D
		for i in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var m: StandardMaterial3D = mat.duplicate()
				m.metallic = 0.38
				m.roughness = 0.3
				m.albedo_color = Color(1.0, 0.84, 0.42)
				m.emission_enabled = true
				m.emission = Color(0.55, 0.36, 0.08)
				m.emission_energy_multiplier = 0.45
				mi.set_surface_override_material(i, m)
	return c


func add_bill(x: float, z: float, yaw: float, w: float) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, w * 0.74)
	mi.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/art/billpaper_420x570_0.png")
	mat.albedo_color = Color(0.6, 0.52, 0.42)
	mat.roughness = 0.95
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	vp.add_child(mi)
	mi.rotation_degrees = Vector3(-90, 0, yaw)
	mi.position = Vector3(x, 0.012, z)


## 左侧暗场 + 四角暗角：文字区压暗但保留木纹，主体只在右侧
func darken_left_and_vignette(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		var ny := float(y) / float(h - 1)
		for x in range(w):
			var nx := float(x) / float(w - 1)
			# 左侧压暗强度：0 ~ 0.78（0 = 不压，0.78 = 很暗），0.06..0.50 平滑过渡
			var left_t := clampf((nx - 0.05) / 0.46, 0.0, 1.0)
			var dip := 1.0 - (left_t * left_t * (3.0 - 2.0 * left_t))
			var dim := lerpf(1.0, 0.26, dip)
			# 压暗时向暖深棕靠，而不是纯黑
			var warm := Color(0.055, 0.032, 0.020)
			var c := img.get_pixel(x, y)
			c = c.lerp(warm, dip * 0.42) * dim
			# 上下边轻压
			var ey := clampf(minf(ny, 1.0 - ny) / 0.14, 0.0, 1.0)
			var ef := lerpf(0.78, 1.0, ey * ey)
			c = Color(c.r * ef, c.g * ef, c.b * ef, 1.0)
			# 四角暗角
			var dx := (nx - 0.5) * 2.0
			var dy := (ny - 0.5) * 2.0
			var rr := sqrt(dx * dx + dy * dy)
			var vf := lerpf(1.0, 0.58, clampf((rr - 0.72) / 0.66, 0.0, 1.0))
			img.set_pixel(x, y, Color(c.r * vf, c.g * vf, c.b * vf, 1.0))


func run() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(1280, 800)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)

	# ── 环境 ──
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0d0704")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.27, 0.20)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.84
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_strength = 0.8
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.25
	env_node.environment = env
	vp.add_child(env_node)

	# ── 木桌（够大铺满画面） ──
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	floor_mi.mesh = plane
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = make_wood_texture()
	wood.roughness = 0.8
	wood.uv1_scale = Vector3(14, 14, 1)
	wood.albedo_color = Color(0.9, 0.84, 0.78)
	floor_mi.material_override = wood
	floor_mi.rotation_degrees = Vector3(0, 90, 0)
	vp.add_child(floor_mi)

	# ── 灯光：全场基础暖光 + 右前主光 + 背后轮廓光 ──
	var ambient_dir := DirectionalLight3D.new()
	ambient_dir.rotation_degrees = Vector3(-72, 24, 0)
	ambient_dir.light_color = Color(1.0, 0.84, 0.68)
	ambient_dir.light_energy = 0.46
	ambient_dir.shadow_enabled = true
	ambient_dir.shadow_blur = 3.0
	vp.add_child(ambient_dir)

	var key := OmniLight3D.new()
	key.position = Vector3(1.6, 2.9, 3.0)
	key.light_color = Color(1.0, 0.86, 0.72)
	key.light_energy = 1.25
	key.omni_range = 30.0
	key.omni_attenuation = 1.1
	key.shadow_enabled = true
	key.shadow_blur = 2.5
	vp.add_child(key)

	var rim := SpotLight3D.new()
	rim.position = Vector3(-1.6, 4.8, -3.2)
	rim.light_color = Color(1.0, 0.64, 0.38)
	rim.light_energy = 3.2
	rim.spot_range = 20.0
	rim.spot_angle = 40.0
	rim.shadow_enabled = true
	vp.add_child(rim)
	rim.look_at_from_position(rim.position, Vector3(1.1, 0.9, 0.1), Vector3.UP)

	var fill := OmniLight3D.new()
	fill.position = Vector3(-2.4, 2.4, 2.6)
	fill.light_color = Color(0.94, 0.78, 0.64)
	fill.light_energy = 0.45
	fill.omni_range = 20.0
	vp.add_child(fill)

	# ── 后排两只猪（更小、更远，形成猪群纵深） ──
	var bg_wood := load_pig("wood")
	place_on_floor(bg_wood, 1.85, -1.95, 0.5, 22.0)
	var bg_black := load_pig("blackgold")
	place_on_floor(bg_black, -1.25, -2.2, 0.5, -18.0)

	# ── 主视觉：大粉猪（原始比例，占画面右半） ──
	var hero := load_pig("piggy")
	vp.add_child(hero)
	place_on_floor(hero, 0.0, 0.0, 1.0, -12.0)

	# ── 手锤：锤头朝左下压向猪头顶，手柄伸向右上 ──
	var hammer_scene: PackedScene = load("res://assets/models/hammer_grip.glb")
	var hammer := hammer_scene.instantiate() as Node3D
	vp.add_child(hammer)
	hammer.scale = Vector3.ONE * 1.42
	hammer.rotation_degrees = Vector3(-84, 96, 42)
	hammer.position = Vector3(1.92, 2.36, 0.5)
	# 锤头降一点亮度，避免强光下白成一块
	for vi in hammer.find_children("*", "MeshInstance3D", true, false):
		var mi := vi as MeshInstance3D
		for i in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var m: StandardMaterial3D = mat.duplicate()
				m.albedo_color = m.albedo_color * Color(0.74, 0.74, 0.74)
				m.roughness = maxf(m.roughness, 0.55)
				mi.set_surface_override_material(i, m)

	# ── 金币：散落桌面 + 右侧金币堆 + 空中飞币 ──
	var coins_flat := [
		Vector3(-0.75, 0.04, 1.3), Vector3(0.3, 0.04, 1.45), Vector3(1.2, 0.04, 1.0),
	]
	for i in range(coins_flat.size()):
		add_coin(coins_flat[i], 0.23, Vector3(-90, float(i * 37), 0))
	# 金币堆（右前方，3 摞；平躺叠放）
	for i in range(3):
		var bx: float = 1.72 + float(i) * 0.26
		var bz: float = 0.82 + float(i % 2) * 0.22
		for k in range(5 - (i % 2) * 2):
			add_coin(Vector3(bx, 0.075 + float(k) * 0.07, bz), 0.23, Vector3(-90, float(i * 31 + k * 17), 0))
	# 空中飞币（从砸击点向右上/左上飞散，避开猪脸）
	var coins_air := [
		[Vector3(0.15, 2.75, -0.25), Vector3(58, 30, 20)],
		[Vector3(1.45, 2.95, 0.05), Vector3(-62, -20, 35)],
		[Vector3(-0.9, 2.3, 0.05), Vector3(48, -35, 25)],
		[Vector3(1.55, 1.75, 0.75), Vector3(30, 50, -55)],
		[Vector3(-0.95, 1.42, 1.05), Vector3(-25, 70, 15)],
	]
	for i in range(coins_air.size()):
		add_coin(coins_air[i][0], 0.24, coins_air[i][1])

	# ── 账单纸：前景与主猪旁 ──
	add_bill(-0.6, 1.6, 14.0, 0.74)
	add_bill(0.6, 1.78, -10.0, 0.62)

	# ── 相机：猪偏右，左侧留暗区 ──
	cam = Camera3D.new()
	cam.fov = 31.0
	cam.near = 0.1
	cam.far = 120.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(2.35, 3.75, 8.2), Vector3(-1.55, 1.05, -0.35), Vector3.UP)
	cam.current = true

	for i in range(14):
		await process_frame
	var img: Image = vp.get_texture().get_image()
	img.save_png(OUT_V2)
	print("SAVED RAW ", OUT_V2)
	darken_left_and_vignette(img)
	img.save_png("E:/game/tmp_workspace/cover_v2_final.png")
	print("SAVED FINAL cover_v2_final.png")
	quit(0)
