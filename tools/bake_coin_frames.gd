## 金币/银币帧烘焙：512px + MSAA 4x，每种金属输出 11 张正面倾角 + 11 张背面倾角 + 2 张平躺
## 用法: godot --path . --script tools/bake_coin_frames.gd
extends SceneTree

const VIEW := 512
const OUT_DIR := "res://tmp_frames"
const TILTS := [-75.0, -60.0, -45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0, 60.0, 75.0]
const FLAT_PITCH := 68.0
const CAM_DIST := 7.0
const CAM_SIZE := 2.3
# 每种金属一套：模型路径 + 叠在贴图上的提亮色（金币原贴图偏铜，提亮回金）
const METALS := {
	"gold": {"model": "res://assets/models/coin_gold_hi.glb", "tint": Color(1.45, 1.58, 1.05)},
	"silver": {"model": "res://assets/models/coin_silver.glb", "tint": Color(1.00, 1.02, 1.06)},
}

var _vp: SubViewport
var _cam: Camera3D
var _coin: Node3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name().contains("headless"):
		push_error("需要窗口渲染")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_setup_view()
	for metal in METALS.keys():
		var cfg: Dictionary = METALS[metal]
		_build_coin(String(cfg["model"]), cfg["tint"])
		# 正面 = 金币绕 X 轴 -90°（鹰徽/$ 朝镜头）；背面 = +90°（人像 + "1918" 朝镜头）
		# 之前背面用 (-90, 180, 0) 只是把正面原地转了个方向，烘出来的还是同一面，赌正反永远同图。
		for i in range(TILTS.size()):
			_coin.rotation_degrees = Vector3(-90.0 + TILTS[i], 0.0, 0.0)
			await _save("%s/coin_%s_%02d.png" % [OUT_DIR, metal, i])
		for i in range(TILTS.size()):
			_coin.rotation_degrees = Vector3(90.0 + TILTS[i], 0.0, 0.0)
			await _save("%s/coin_%s_back_%02d.png" % [OUT_DIR, metal, i])
		_set_cam_pitch(FLAT_PITCH)
		_coin.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		await _save("%s/coin_%s_flat.png" % [OUT_DIR, metal])
		_coin.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		# 背面帧整体转 180°：物理上没问题（翻过来的币本来就是倒的），但落定后玩家要读的是人像和"1918"，
		# 倒着印看着像穿帮，正过来更像一枚真的摆正的纪念币。
		await _save("%s/coin_%s_flat_back.png" % [OUT_DIR, metal], true)
		for i in range(TILTS.size()):
			_rotate_180("%s/coin_%s_back_%02d.png" % [OUT_DIR, metal, i])
		_coin.queue_free()
		_coin = null
	print("DONE")
	quit(0)

func _setup_view() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(VIEW, VIEW)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_vp)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = CAM_SIZE
	_vp.add_child(_cam)
	_set_cam_pitch(90.0)
	_cam.current = true

	var key := DirectionalLight3D.new()
	key.position = Vector3(-4.2, 2.4, 3.4)
	key.light_energy = 0.9
	key.look_at_from_position(key.position, Vector3.ZERO)
	_vp.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.position = Vector3(3.2, 1.6, -4)
	fill.light_energy = 0.35
	fill.look_at_from_position(fill.position, Vector3.ZERO)
	_vp.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.position = Vector3(-2.5, 2.0, -3.0)
	rim.light_energy = 0.4
	rim.look_at_from_position(rim.position, Vector3.ZERO)
	_vp.add_child(rim)

func _build_coin(model_path: String, tint: Color) -> void:
	var scene: PackedScene = load(model_path)
	_coin = scene.instantiate() as Node3D
	_vp.add_child(_coin)
	for mi in _coin.find_children("*", "MeshInstance3D", true):
		var mesh: Mesh = mi.mesh
		for s in range(mesh.get_surface_count()):
			var m := mesh.surface_get_material(s)
			if m is StandardMaterial3D:
				m = m.duplicate() as StandardMaterial3D
				m.metallic = 0.25
				m.roughness = 0.38
				m.metallic_specular = 0.55
				m.albedo_color = tint
				mi.set_surface_override_material(s, m)

## pitch=90 为正上方俯视；小于 90 则相机抬高侧倾，露出币的厚度
func _set_cam_pitch(deg: float) -> void:
	var rad := deg_to_rad(deg)
	_cam.position = Vector3(0.0, CAM_DIST * sin(rad), CAM_DIST * cos(rad))
	_cam.look_at_from_position(_cam.position, Vector3.ZERO, Vector3(0, 1, 0) if deg < 89.0 else Vector3(0, 0, -1))

func _save(path: String, rot180 := false) -> void:
	for i in range(14):
		await get_root().get_tree().process_frame
	var img: Image = _vp.get_texture().get_image()
	if rot180:
		img.rotate_180()
	img.save_png(ProjectSettings.globalize_path(path))
	print("SAVED " + path)

func _rotate_180(path: String) -> void:
	var full := ProjectSettings.globalize_path(path)
	var img := Image.load_from_file(full)
	if img == null:
		return
	img.rotate_180()
	img.save_png(full)
