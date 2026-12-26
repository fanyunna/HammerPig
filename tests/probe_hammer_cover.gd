extends SceneTree

## 封面锤子姿态对照：同一封面机位，依次切换锤子旋转，各输出一张小图
## 运行：godot --path . --script res://tests/probe_hammer_cover.gd

func _initialize() -> void:
	run.call_deferred()

func make_wood_texture() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	img.fill(Color("#3a2517"))
	return ImageTexture.create_from_image(img)

func run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 400)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#100905")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.27, 0.20)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env_node.environment = env
	vp.add_child(env_node)

	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	floor_mi.mesh = plane
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = make_wood_texture()
	wood.roughness = 0.85
	floor_mi.material_override = wood
	vp.add_child(floor_mi)

	var key := OmniLight3D.new()
	key.position = Vector3(1.6, 2.9, 3.0)
	key.light_color = Color(1.0, 0.86, 0.72)
	key.light_energy = 1.5
	key.omni_range = 30.0
	vp.add_child(key)

	var pig: Node3D = null
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
	for t in cfg.get("pig_types", []):
		if String(t.get("id", "")) == "piggy":
			pig = Pig3D.make_display_model(t)
	vp.add_child(pig)
	var box := AABB()
	var first := true
	for vi in pig.find_children("*", "VisualInstance3D", true, false):
		var b: AABB = (vi as VisualInstance3D).global_transform * (vi as VisualInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var c := box.get_center()
	pig.position += Vector3(-c.x, -box.position.y, -c.z)

	var scene: PackedScene = load("res://assets/models/hammer_grip.glb")
	var hammer := scene.instantiate() as Node3D
	vp.add_child(hammer)
	hammer.scale = Vector3.ONE * 1.5

	var cam := Camera3D.new()
	cam.fov = 31.0
	cam.near = 0.1
	cam.far = 120.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(2.35, 3.75, 8.2), Vector3(-1.55, 1.05, -0.35), Vector3.UP)
	cam.current = true

	var rots := [
		["G", Vector3(-84, 96, 42), Vector3(2.15, 2.5, 0.45)],
		["H", Vector3(-78, 86, 52), Vector3(2.2, 2.55, 0.5)],
		["I", Vector3(-95, 105, 20), Vector3(2.05, 2.5, 0.5)],
		["J", Vector3(-70, 75, 45), Vector3(2.25, 2.6, 0.55)],
		["K", Vector3(-100, 115, 50), Vector3(2.1, 2.7, 0.5)],
		["L", Vector3(-88, 115, 60), Vector3(2.2, 2.65, 0.5)],
	]
	for r in rots:
		hammer.rotation_degrees = r[1]
		hammer.position = r[2]
		for i in range(6):
			await process_frame
		var img: Image = vp.get_texture().get_image()
		var path := "E:/game/tmp_workspace/hammer_pose_%s.png" % r[0]
		img.save_png(path)
		print("SAVED ", path, " rot=", r[1])
	quit(0)
