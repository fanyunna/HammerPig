extends Control
## 我的背包页的木纹装饰层：运行时在最底层插入色块，用着色器画出木纹底、9 个凹格与详情面板底。
## 只做外观、不参与交互；后续要换成正式美术贴图时，替换这里的材质参数即可。

const WOOD_SHADER := preload("res://shaders/wood_grain.gdshader")
const SLOT_SHADER := preload("res://shaders/item_slot.gdshader")

const FRAME_PATH := "BagFrame"
const DETAIL_PATH := "BagFrame/BagInner/BagBody/BagRow/DetailPanel"
const PREVIEW_PATH := "BagFrame/BagInner/BagBody/BagRow/DetailPanel/DetailMargin/DetailBox/PreviewFrame"
const SLOT_PATHS := [
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/HammerRow/HammerSlot1",
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/HammerRow/HammerSlot2",
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/HammerRow/HammerSlot3",
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/SkillGrid/SkillSlot1",
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/SkillGrid/SkillSlot2",
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/SkillGrid/SkillSlot3",
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/SkillGrid/SkillSlot4",
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/SkillGrid/SkillSlot5",
	"BagFrame/BagInner/BagBody/BagRow/LeftCol/SkillGrid/SkillSlot6",
]


func _ready() -> void:
	# 页面外围：近黑的深色木纹，和中央木框拉开层次
	_add_wood(self, 0.0, {
		"base_color": Color(0.055, 0.038, 0.022),
		"grain_color": Color(0.115, 0.08, 0.045),
		"plank_height": 150.0,
		"frame_band": 0.0,
		"corner_radius": 0.0,
		"vignette": 0.5,
		"grain_strength": 0.2,
		"seed": 5.0,
	})
	# 中央木框：暖棕木板 + 画框浮雕带（带内缘亮棱 / 外缘暗槽）
	_add_wood(_node(FRAME_PATH), 4.0, {
		"base_color": Color(0.40, 0.25, 0.12),
		"grain_color": Color(0.58, 0.40, 0.21),
		"plank_height": 94.0,
		"frame_band": 26.0,
		"corner_radius": 6.0,
		"vignette": 0.14,
		"grain_strength": 0.34,
		"seed": 2.0,
	})
	# 详情面板：更深的木色，纹理拉大，弱化存在感让文字更清楚
	_add_wood(_node(DETAIL_PATH), 2.0, {
		"base_color": Color(0.25, 0.16, 0.09),
		"grain_color": Color(0.35, 0.24, 0.14),
		"plank_height": 190.0,
		"frame_band": 0.0,
		"corner_radius": 8.0,
		"vignette": 0.12,
		"grain_strength": 0.26,
		"seed": 9.0,
	})
	for i in SLOT_PATHS.size():
		_add_slot(_node(SLOT_PATHS[i]), 10.0, float(i) * 3.7 + 1.0)
	_add_slot(_node(PREVIEW_PATH), 12.0, 41.0)


func _node(path: String) -> Control:
	return get_node_or_null(path) as Control


## 木纹层：inset 让开 Panel 的金色描边，避免盖住边框
func _add_wood(parent: Control, inset: float, params: Dictionary) -> void:
	if parent == null:
		return
	var rect := _make_layer(parent, inset)
	var mat := ShaderMaterial.new()
	mat.shader = WOOD_SHADER
	for key in params:
		mat.set_shader_parameter(key, params[key])
	rect.material = mat
	_bind_size(rect, mat)


## 凹格层：金色斜面环 + 深色内凹
func _add_slot(parent: Control, radius: float, seed_value: float) -> void:
	if parent == null:
		return
	var rect := _make_layer(parent, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = SLOT_SHADER
	mat.set_shader_parameter("corner_radius", radius)
	mat.set_shader_parameter("seed", seed_value)
	rect.material = mat
	_bind_size(rect, mat)


func _make_layer(parent: Control, inset: float) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	parent.move_child(rect, 0) # 永远垫在最底层，不挡文字与按钮
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.offset_left = inset
	rect.offset_top = inset
	rect.offset_right = -inset
	rect.offset_bottom = -inset
	return rect


## 着色器按像素尺寸做 SDF / 板缝，尺寸变化时必须同步给 uniform
func _bind_size(rect: ColorRect, mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("rect_size", rect.size)
	rect.resized.connect(func() -> void:
		mat.set_shader_parameter("rect_size", rect.size))
