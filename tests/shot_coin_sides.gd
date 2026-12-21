## 检查模型正反面是否不同：俯视正面 / 俯视反面 / 绕Y翻转180
## 用法: godot --path . --script tests/shot_coin_sides.gd
extends SceneTree

const MODEL := "res://assets/models/coin_gold_hi.glb"
const TINT := Color(1.45, 1.58, 1.05)

var cases := [
	{"id": "front", "rot": Vector3(-90.0, 0.0, 0.0)},
	{"id": "flip_x", "rot": Vector3(90.0, 0.0, 0.0)},
	{"id": "y180", "rot": Vector3(-90.0, 180.0, 0.0)},
]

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
	vp.size = Vector2i(384, 384)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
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

	var scene: PackedScene = load(MODEL)
	var coin := scene.instantiate() as Node3D
	coin.rotation_degrees = c["rot"]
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

	for i in range(12):
		await get_root().get_tree().process_frame
	var img: Image = vp.get_texture().get_image()
	img.save_png("res://tmp_side_%s.png" % c["id"])
	print("SAVED tmp_side_%s.png" % c["id"])
	vp.queue_free()
