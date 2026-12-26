class_name PixelVFXLayer
extends CanvasLayer

## 拖入主世界正在使用的 Camera2D
@export var main_camera: Camera2D
## 项目的基准像素分辨率（与像素画基准一致）
@export var base_resolution: Vector2i = Vector2i(480, 270)
## 缩放补偿：
## - 如果项目窗口逻辑分辨率设为 480x270（Stretch Mode = canvas_items），保持 1.0
## - 如果项目窗口是 1920x1080 且靠主相机 zoom = (4, 4) 放大像素画，此处填 4.0
@export var camera_zoom_divisor: float = 1.0

@onready var sub_viewport: SubViewport = $SubViewport
@onready var display_rect: TextureRect = $DisplayRect
@onready var vfx_camera: Camera2D = $SubViewport/VFXCamera
@onready var vfx_root: Node2D = $SubViewport/VFXRoot


func _ready() -> void:
	add_to_group(&"pixel_vfx_layer")
	# 确保在相机跟随/震屏更新后再同步 VFXCamera，避免差一帧抖动
	process_priority = 100

	# 1. 强制锁定像素级渲染参数（关闭 MSAA 2D，避免半透明灰边）
	sub_viewport.size = base_resolution
	sub_viewport.transparent_bg = true
	sub_viewport.msaa_2d = Viewport.MSAA_DISABLED
	sub_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sub_viewport.snap_2d_transforms_to_pixel = true
	sub_viewport.snap_2d_vertices_to_pixel = true

	# 2. 代码动态绑定 ViewportTexture，避免编辑器保存时出现路径丢失报错
	display_rect.texture = sub_viewport.get_texture()
	display_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	display_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_sync_camera()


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
