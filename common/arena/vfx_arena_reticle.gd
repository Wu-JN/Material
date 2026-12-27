class_name VfxArenaReticle
extends Node2D

## 公用试炼场 2.5D 像素椭圆地面落点准星（锁定 VfxSpace.Z_GROUND_DECAL 与 GROUND_Y_SCALE）

const RETICLE_RADIUS: float = 10.0
const SEGMENTS: int = 16

@export var reticle_color: Color = Color(1.0, 0.78, 0.35, 0.85):
	set(v):
		reticle_color = v
		queue_redraw()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = VfxSpace.Z_GROUND_DECAL
	queue_redraw()


func _draw() -> void:
	var semi: Vector2 = VfxSpace.circle_to_ground_ellipse(RETICLE_RADIUS)
	var ring_col: Color = Color(reticle_color.r, reticle_color.g, reticle_color.b, reticle_color.a * 0.78)
	for i: int in range(SEGMENTS):
		var a0: float = (float(i) / float(SEGMENTS)) * TAU
		var a1: float = (float(i + 1) / float(SEGMENTS)) * TAU
		var p0: Vector2 = Vector2(cos(a0) * semi.x, sin(a0) * semi.y).round()
		var p1: Vector2 = Vector2(cos(a1) * semi.x, sin(a1) * semi.y).round()
		draw_line(p0, p1, ring_col, 1.0, false)

	draw_rect(Rect2(-1.0, 0.0, 3.0, 1.0), reticle_color, true)
	draw_line(Vector2(-semi.x - 3.0, 0.0), Vector2(-semi.x + 1.0, 0.0), reticle_color, 1.0, false)
	draw_line(Vector2(semi.x - 1.0, 0.0), Vector2(semi.x + 3.0, 0.0), reticle_color, 1.0, false)
	draw_line(Vector2(0.0, -semi.y - 2.0), Vector2(0.0, -semi.y + 1.0), reticle_color, 1.0, false)
	draw_line(Vector2(0.0, semi.y - 1.0), Vector2(0.0, semi.y + 2.0), reticle_color, 1.0, false)
