class_name PixelVFXLayer
extends CanvasLayer

## 拖入主世界正在使用的 Camera2D
@export var main_camera: Camera2D
## 仅作为无视口时的兜底默认值；expand 模式下会自动跟随主视口可见逻辑尺寸
@export var base_resolution: Vector2i = Vector2i(480, 270)
## 缩放补偿：
## - 如果项目窗口逻辑分辨率设为 480x270（Stretch Mode = canvas_items），保持 1.0
## - 如果项目窗口是 1920x1080 且靠主相机 zoom = (4, 4) 放大像素画，此处填 4.0
@export var camera_zoom_divisor: float = 1.0
## 是否在 _ready() 中将本层的 VFXRoot 注册为 VFXPool 默认视觉容器（双层 PixelVFXLayer 时副层可关闭）
@export var register_as_default_pool_root: bool = true

@onready var sub_viewport: SubViewport = $SubViewport
@onready var display_rect: TextureRect = $DisplayRect
@onready var vfx_camera: Camera2D = $SubViewport/VFXCamera
@onready var vfx_root: Node2D = $SubViewport/VFXRoot


func _ready() -> void:
	add_to_group(&"pixel_vfx_layer")
	# 确保在相机跟随/震屏更新后再同步 VFXCamera，避免差一帧抖动
	process_priority = 100

	# 1. 强制锁定像素级渲染参数（关闭 MSAA 2D，避免半透明灰边）
	sub_viewport.transparent_bg = true
	sub_viewport.msaa_2d = Viewport.MSAA_DISABLED
	sub_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sub_viewport.snap_2d_transforms_to_pixel = true
	sub_viewport.snap_2d_vertices_to_pixel = true

	# 2. 左上角锚点 + 手动 1:1 居中尺寸，避免 expand / 非整除窗口下被 Full Rect 强行拉伸
	display_rect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	display_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display_rect.stretch_mode = TextureRect.STRETCH_SCALE
	display_rect.texture = sub_viewport.get_texture()
	display_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	display_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 3. 监听主视口尺寸变化并立即执行一次同步
	get_viewport().size_changed.connect(_update_viewport_size)
	_update_viewport_size()
	_sync_camera()
	if register_as_default_pool_root:
		VFXPool.register_vfx_root(vfx_root)


func _update_viewport_size() -> void:
	var vp := get_viewport()
	if vp == null:
		return

	var divisor := maxf(camera_zoom_divisor, 0.0001)
	var visible_size := vp.get_visible_rect().size
	if visible_size.x <= 0.0 or visible_size.y <= 0.0:
		visible_size = Vector2(base_resolution) * divisor

	# 向上取整覆盖整个扩展视口，并补齐为偶数消除 Camera2D 半像素偏移
	var w := maxi(2, int(ceilf(visible_size.x / divisor)))
	var h := maxi(2, int(ceilf(visible_size.y / divisor)))
	w += w & 1
	h += h & 1
	var target_size := Vector2i(w, h)

	# 仅在尺寸真正变化时重建 SubViewport 帧缓冲，避免无效显存分配
	if sub_viewport.size != target_size:
		sub_viewport.size = target_size

	# 严格 1:1 映射到主视口并居中对齐（多出的 <=1px 自然裁在屏外，零拉伸变形）
	var rect_size := Vector2(target_size) * divisor
	display_rect.size = rect_size
	display_rect.position = (visible_size - rect_size) * 0.5


func _process(_delta: float) -> void:
	_sync_camera()


func _sync_camera() -> void:
	if not is_instance_valid(main_camera):
		return
	# get_screen_center_position() 自动包含平滑跟随、偏移和边界限制
	# .round() 确保特效层相机严格对齐整数像素，消除镜头移动时的边缘闪烁
	vfx_camera.global_position = main_camera.get_screen_center_position().round()
	vfx_camera.zoom = main_camera.zoom / maxf(camera_zoom_divisor, 0.0001)
	vfx_camera.rotation = main_camera.rotation


## 通用生成接口：直接传入主世界的坐标，特效会自动出现在对应位置
func spawn_vfx(vfx_scene: PackedScene, world_pos: Vector2, rot: float = 0.0) -> Node2D:
	var instance := vfx_scene.instantiate() as Node2D
	vfx_root.add_child(instance)
	instance.global_position = world_pos
	instance.rotation = rot
	return instance
