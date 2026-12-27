class_name VfxSpace
extends RefCounted

## 全项目唯一 2.5D 空间标准常数与辅助工具（零状态纯静态类，不注册 Autoload）
## 所有特效地面透视压扁、活动边界、层级深度与全屏后处理层级均以本类为唯一真源。

const VIEWPORT_SIZE: Vector2 = Vector2(480.0, 270.0)
## 全局唯一地面 2.5D 透视压扁比（圆在地面上呈现为宽高比 2:1 的椭圆）
const GROUND_Y_SCALE: float = 0.5
const GROUND_SCALE: Vector2 = Vector2(1.0, GROUND_Y_SCALE)
## 统一远景地平线 Y 坐标（162 / 270 = 60%，天空占上方 60%、地面纵深占下方 40%）
const HORIZON_Y: float = 162.0
## 可交互地面活动区域矩形（X: 36..444, Y: 174..258，适配 40% 地面纵深并留出边距）
const ARENA_BOUNDS: Rect2 = Rect2(Vector2(36.0, 174.0), Vector2(408.0, 84.0))
## 公用试炼场默认施法者站位与默认目标靶心
const DEFAULT_CASTER_POS: Vector2 = Vector2(76.0, 218.0)
const DEFAULT_TARGET_POS: Vector2 = Vector2(296.0, 218.0)

## 标准 4 层渲染深度契约
## 1) 地面贴花层（阵图 / 弹坑 / 涟漪 / 地面气浪 / 准星，占用 -10..-6）
const Z_GROUND_DECAL: int = -10
## 2) 实体 Y-Sort 层（主世界 y_sort_enabled 角色/木桩 + 离屏地表立牌符箓，占用 0..5）
const Z_ENTITY_YSORT: int = 0
## 3) 空中与爆发层（投射物 / 物理火星 / 高空阵 / 蘑菇云 / 光束与空爆粒子，占用 10..16）
const Z_AIRBORNE: int = 10
## 4) 全屏后处理层（主视口顶层 ScreenVFXLayer CanvasLayer；调试 HUD 置于 layer=60）
const SCREEN_VFX_CANVAS_LAYER: int = 50


## 将标准圆形半径转换为 2.5D 地面椭圆半轴 (rx, ry)
static func circle_to_ground_ellipse(radius: float) -> Vector2:
	var r: float = maxf(0.0, radius)
	return Vector2(r, r * GROUND_Y_SCALE)


## 生成符合全局地面透视压扁比的节点 scale
static func ground_scale(scale_x: float = 1.0) -> Vector2:
	return Vector2(scale_x, scale_x * GROUND_Y_SCALE)


## 判断世界坐标释放点是否位于地面可交互区域内
static func is_in_arena(world_pos: Vector2) -> bool:
	return ARENA_BOUNDS.has_point(world_pos)


## 将世界坐标钳制到地面可交互区域内（可选对齐整数像素）
static func clamp_to_arena(world_pos: Vector2, snap_pixel: bool = true) -> Vector2:
	var clamped: Vector2 = Vector2(
		clampf(world_pos.x, ARENA_BOUNDS.position.x, ARENA_BOUNDS.end.x),
		clampf(world_pos.y, ARENA_BOUNDS.position.y, ARENA_BOUNDS.end.y)
	)
	return clamped.round() if snap_pixel else clamped


## 判定点是否落在以 center 为中心、radius 为基准半径的 2.5D 地面椭圆内
static func is_point_in_ground_ellipse(point: Vector2, center: Vector2, radius: float) -> bool:
	var semi: Vector2 = circle_to_ground_ellipse(radius)
	if semi.x <= 0.0001 or semi.y <= 0.0001:
		return false
	var dx: float = (point.x - center.x) / semi.x
	var dy: float = (point.y - center.y) / semi.y
	return (dx * dx + dy * dy) <= 1.0
