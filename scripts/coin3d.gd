extends SubViewport
class_name Coin3D

## 3D 硬币渲染器：用户雕塑的美元硬币（金/银双配色 GLB）渲成纹理，
## 供飞币（金币）与命中爆币（银币）绘制；翻转的左右压缩由 main.gd 用 x-scale 实现。
const VIEW_SIZE := 256
const ASSETS := {
	"gold": "res://assets/models/coin_gold.glb",
	"silver": "res://assets/models/coin_silver.glb",
}
static var variant := "gold" # "gold" | "silver"，建实例前设置
static var back_face := false # true 时把币翻过来渲背面，掉落币正反面混合用


func _ready() -> void:
	size = Vector2i(VIEW_SIZE, VIEW_SIZE)
	transparent_bg = true
	own_world_3d = true
	render_target_update_mode = UPDATE_ALWAYS
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.3
	camera.position = Vector3(0.0, 7.0, 0.01)
	# 正上方俯视币面；指定屏幕上方向，避免相机朝下时 up 向量与视线平行。
	camera.look_at_from_position(camera.position, Vector3.ZERO, Vector3(0, 0, -1))
	camera.current = true
	add_child(camera)
	# 灯光对齐 hammer3d（Key/Fill/Rim）：顶光提亮币面浮雕，暖 rim 不适合银币故用白光
	var key := DirectionalLight3D.new()
	key.position = Vector3(-4.2, 2.4, 3.4)
	key.light_energy = 0.9
	key.look_at_from_position(key.position, Vector3.ZERO)
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.position = Vector3(3.2, 1.6, -4)
	fill.light_energy = 0.35
	fill.look_at_from_position(fill.position, Vector3.ZERO)
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.position = Vector3(-2.5, 2.0, -3.0)
	rim.light_energy = 0.4
	rim.look_at_from_position(rim.position, Vector3.ZERO)
	add_child(rim)
	var path: String = ASSETS.get(variant, ASSETS["gold"])
	if not ResourceLoader.exists(path):
		push_warning("硬币模型缺失：" + path)
		return
	var scene: PackedScene = load(path)
	var coin := scene.instantiate() as Node3D
	# FBX 里币面法线沿 ±Z（竖直面），俯视相机要看币面 → 绕 X 轴放倒（+Z 转到 +Y）
	# back_face 时翻 90° 让另一面朝上：掉落的币不能全是同一面图案
	coin.rotation_degrees.x = 90.0 if back_face else -90.0
	add_child(coin)
	# 卡通化调材质：无 HDR 反射环境时纯金属会发黑，调低金属度保留亮色块（贴游戏低模卡通风）
	for mi in coin.find_children("*", "MeshInstance3D", true):
		var mesh: Mesh = mi.mesh
		for s in range(mesh.get_surface_count()):
			var m := mesh.surface_get_material(s)
			if m is StandardMaterial3D:
				m.metallic = 0.25
				m.roughness = 0.38
				m.metallic_specular = 0.55
				if variant == "gold":
					m.albedo_color = Color(1.00, 0.85, 0.50) # 浅金：蓝通道从 0.14 提到 0.50，浮雕明暗层次可见，仍是金币色
