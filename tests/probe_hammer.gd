extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 700)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8a8f99")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.9
	env_node.environment = env
	vp.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.2
	vp.add_child(sun)

	var rots := [Vector3(0, 0, 0), Vector3(-90, 0, 0), Vector3(-90, 90, 0), Vector3(-90, 180, 0)]
	var xs := [-4.2, -1.4, 1.4, 4.2]
	var scene: PackedScene = load("res://assets/models/hammer_grip.glb")
	for i in range(4):
		var h := scene.instantiate() as Node3D
		vp.add_child(h)
		h.position = Vector3(xs[i], 0, 0)
		h.rotation_degrees = rots[i]
		var label := Label3D.new()
		label.text = str(rots[i])
		label.position = Vector3(xs[i], -1.9, 1.5)
		label.pixel_size = 0.006
		label.font_size = 48
		vp.add_child(label)

	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.fov = 34
	cam.look_at_from_position(Vector3(0, 4.6, 9.6), Vector3(0, 0, 0), Vector3.UP)
	cam.current = true

	for i in range(10):
		await process_frame
	var img: Image = vp.get_texture().get_image()
	img.save_png("E:/game/tmp_workspace/probe_hammer.png")
	print("SAVED probe_hammer.png")
	quit(0)
