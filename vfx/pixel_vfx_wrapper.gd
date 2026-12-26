class_name PixelVFXWrapper
extends Node2D

@export var canvas_size: Vector2i = Vector2i(128, 128)

@onready var sub_viewport: SubViewport = $SubViewport
@onready var display_sprite: Sprite2D = $DisplaySprite
@onready var vfx_container: Node2D = $SubViewport/VFXContainer


func _ready() -> void:
	sub_viewport.size = canvas_size
	sub_viewport.transparent_bg = true
	sub_viewport.msaa_2d = Viewport.MSAA_DISABLED
	sub_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sub_viewport.snap_2d_transforms_to_pixel = true
	sub_viewport.snap_2d_vertices_to_pixel = true
	vfx_container.position = Vector2(canvas_size) * 0.5
	display_sprite.texture = sub_viewport.get_texture()
	display_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## 在局部 SubViewport 画布中心生成独立特效，用于参与主世界 Y-Sort / Z-Index
func spawn_local_vfx(vfx_scene: PackedScene) -> Node2D:
	var instance := vfx_scene.instantiate() as Node2D
	vfx_container.add_child(instance)
	instance.position = Vector2.ZERO
	return instance
