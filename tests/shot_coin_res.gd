## 金币清晰度对比：分辨率 / MSAA
## 用法: godot --path . --script tests/shot_coin_res.gd
extends SceneTree

var cases := [
	{"id": "r256", "size": 256, "msaa": Viewport.MSAA_DISABLED},
	{"id": "r512", "size": 512, "msaa": Viewport.MSAA_DISABLED},
	{"id": "r512_msaa", "size": 512, "msaa": Viewport.MSAA_4X},
	{"id": "r1024_msaa", "size": 1024, "msaa": Viewport.MSAA_4X},
]

const MODEL := "res://assets/models/coin_gold_hi.glb"
const TINT := Color(1.45, 1.30, 1.00)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name().contains("headless"):
		push_error("需要窗口渲染")
		quit(1)
		return
	for c in cases:
		await _shot(c)
	quit(0)

func _shot(c: Dictionary) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(c["size"], c["size"])
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = c["msaa"]
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.3
	camera.position = Vector3(0.0, 7.0, 0.01)
	camera.look_at_from_position(camera.position, Vector3.ZERO, Vector3(0, 0, -1))
	camera.current = true
	vp.add_child(camera)

	var key := DirectionalLight3D.new()
	key.position = Vector3(-4.2, 2.4, 3.4)
	key.light_energy = 0.9
	key.look_at_from_position(key.position, Vector3.ZERO)
	vp.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.position = Vector3(3.2, 1.6, -4)
	fill.light_energy = 0.35
	fill.look_at_from_position(fill.position, Vector3.ZERO)
	vp.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.position = Vector3(-2.5, 2.0, -3.0)
	rim.light_energy = 0.4
	rim.look_at_from_position(rim.position, Vector3.ZERO)
	vp.add_child(rim)

	var scene: PackedScene = load(MODEL)
	var coin := scene.instantiate() as Node3D
	coin.rotation_degrees.x = -90.0
	vp.add_child(coin)

	for mi in coin.find_children("*", "MeshInstance3D", true):
		var mesh: Mesh = mi.mesh
		for s in range(mesh.get_surface_count()):
			var m := mesh.surface_get_material(s)
			if m is StandardMaterial3D:
				m.metallic = 0.25
				m.roughness = 0.38
				m.metallic_specular = 0.55
				m.albedo_color = TINT

	for i in range(16):
		await get_root().get_tree().process_frame
	var img: Image = vp.get_texture().get_image()
	img.save_png("res://tmp_coin_%s.png" % c["id"])
	print("SAVED tmp_coin_%s.png  %dx%d msaa=%d" % [c["id"], img.get_width(), img.get_height(), c["msaa"]])
	vp.queue_free()
