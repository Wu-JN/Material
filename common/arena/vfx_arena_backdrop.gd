class_name VfxArenaBackdrop
extends Node2D

## 公用试炼场程序化 2.5D 像素风背景（仅用于预览调试，正式导出时随 common/arena/ 一并剔除）
## 所有地平线高度、活动边界与 0.5 椭圆校准标尺均直接读取 VfxSpace 常量。

const SKY_BAND_TOP: Color = Color("#0c0b17")
const SKY_BAND_MID: Color = Color("#131122")
const SKY_BAND_LOW: Color = Color("#1c172c")
const MOON_COL: Color = Color("#d8d0be")
const MOON_SHADE_COL: Color = Color("#b5ac98")
const MTN_FAR_COL: Color = Color("#110f1d")
const MTN_MID_COL: Color = Color("#161324")

const BALUSTRADE_DARK: Color = Color("#181623")
const BALUSTRADE_TOP: Color = Color("#2a2638")
const BALUSTRADE_EDGE: Color = Color("#0e0d16")

const FLOOR_COLORS: Array[Color] = [
	Color("#1a1822"),
	Color("#1b1924"),
	Color("#1d1a26"),
	Color("#1f1c28"),
	Color("#201d28"),
]
const GROUT_DARK: Color = Color("#13111a")
const GROUT_HIGHLIGHT: Color = Color("#24212f")
const BOUNDS_COL: Color = Color("#342e42")
const ELLIPSE_INNER_COL: Color = Color(0.32, 0.29, 0.40, 0.45)
const ELLIPSE_OUTER_COL: Color = Color(0.28, 0.25, 0.36, 0.36)
const CENTER_TICK_COL: Color = Color(0.42, 0.38, 0.52, 0.55)

const VANISHING_POINT: Vector2 = Vector2(240.0, 118.0)
const FLOOR_ROWS: Array[float] = [166.0, 174.0, 184.0, 196.0, 210.0, 226.0, 246.0, 268.0]
const CONVERGE_BOTTOM_XS: Array[float] = [-80.0, 0.0, 80.0, 160.0, 240.0, 320.0, 400.0, 480.0, 560.0]
const PIER_XS: Array[float] = [40.0, 140.0, 240.0, 340.0, 440.0]


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


func _draw() -> void:
	var vp: Vector2 = VfxSpace.VIEWPORT_SIZE
	var h_y: float = VfxSpace.HORIZON_Y
	var pad_x: float = 240.0
	var pad_top: float = 160.0
	var pad_bot: float = 180.0
	var full_w: float = vp.x + pad_x * 2.0

	# 1. 三阶暮夜天空（y = 0 .. HORIZON_Y = 162，占画面上方 60%）
	draw_rect(Rect2(-pad_x, -pad_top, full_w, pad_top + h_y * 0.48), SKY_BAND_TOP, true)
	draw_rect(Rect2(-pad_x, h_y * 0.48, full_w, h_y * 0.30), SKY_BAND_MID, true)
	draw_rect(Rect2(-pad_x, h_y * 0.78, full_w, h_y * 0.22 + 6.0), SKY_BAND_LOW, true)

	# 像素星点（稀疏克制，避开顶部 HUD 区域）
	for sp: Vector2 in [
		Vector2(48.0, 36.0), Vector2(96.0, 58.0), Vector2(158.0, 42.0),
		Vector2(214.0, 72.0), Vector2(288.0, 40.0), Vector2(332.0, 68.0),
		Vector2(436.0, 46.0), Vector2(462.0, 88.0), Vector2(24.0, 82.0),
		Vector2(124.0, 96.0), Vector2(310.0, 92.0), Vector2(418.0, 78.0),
	]:
		draw_rect(Rect2(sp, Vector2(1.0, 1.0)), Color(0.75, 0.74, 0.86, 0.48), true)

	# 像素满月（右上侧避开顶部 HUD 与中心高空特效区域）
	_draw_pixel_moon(Vector2(392.0, 56.0))

	# 阶梯远山剪影（压在低处并留空中央，衬托高空蘑菇云与符雨）
	var far_mtn: PackedVector2Array = PackedVector2Array([
		Vector2(-pad_x, h_y), Vector2(-60.0, 122.0), Vector2(20.0, 114.0), Vector2(88.0, 130.0),
		Vector2(156.0, 140.0), Vector2(228.0, 148.0), Vector2(304.0, 138.0), Vector2(368.0, 124.0),
		Vector2(442.0, 116.0), Vector2(vp.x + pad_x, h_y),
	])
	draw_colored_polygon(far_mtn, MTN_FAR_COL)

	var mid_mtn: PackedVector2Array = PackedVector2Array([
		Vector2(-pad_x, h_y), Vector2(4.0, 138.0), Vector2(68.0, 144.0), Vector2(138.0, 150.0),
		Vector2(240.0, 154.0), Vector2(338.0, 148.0), Vector2(414.0, 138.0), Vector2(vp.x + pad_x, h_y),
	])
	draw_colored_polygon(mid_mtn, MTN_MID_COL)

	# 2. 2.5D 石板道场地面（y = 162 .. 270，占画面下方 40%）
	draw_rect(Rect2(-pad_x, h_y, full_w, vp.y - h_y + pad_bot), FLOOR_COLORS[0], true)
	for i: int in range(FLOOR_ROWS.size()):
		var y0: float = FLOOR_ROWS[i]
		var y1: float = FLOOR_ROWS[i + 1] if i + 1 < FLOOR_ROWS.size() else (vp.y + pad_bot)
		var col_idx: int = clampi(int(floorf(float(i) * 0.6)), 0, FLOOR_COLORS.size() - 1)
		draw_rect(Rect2(-pad_x, y0, full_w, y1 - y0), FLOOR_COLORS[col_idx], true)
		draw_line(Vector2(-pad_x, y0), Vector2(vp.x + pad_x, y0), GROUT_DARK, 1.0, false)
		if i > 0:
			draw_line(Vector2(-pad_x, y0 + 1.0), Vector2(vp.x + pad_x, y0 + 1.0), GROUT_HIGHLIGHT, 1.0, false)

	# 地平线石栏（位于 y = 156..166，紧贴 VfxSpace.HORIZON_Y = 162）
	draw_rect(Rect2(-pad_x, h_y - 6.0, full_w, 10.0), BALUSTRADE_DARK, true)
	draw_rect(Rect2(-pad_x, h_y - 6.0, full_w, 2.0), BALUSTRADE_TOP, true)
	draw_rect(Rect2(-pad_x, h_y + 3.0, full_w, 1.0), BALUSTRADE_EDGE, true)
	for px: float in PIER_XS:
		draw_rect(Rect2(px - 6.0, h_y - 10.0, 12.0, 14.0), BALUSTRADE_DARK, true)
		draw_rect(Rect2(px - 7.0, h_y - 12.0, 14.0, 3.0), BALUSTRADE_TOP, true)
		draw_rect(Rect2(px + 5.0, h_y - 10.0, 1.0, 14.0), BALUSTRADE_EDGE, true)

	# 微妙 2.5D 透视收敛引导线（向灭点 (240, 118) 收敛，裁剪在地面 y=[166, 270+]）
	var y_top: float = 166.0
	var y_bot: float = vp.y + 40.0
	for bx: float in CONVERGE_BOTTOM_XS:
		var t_top: float = (y_top - VANISHING_POINT.y) / (y_bot - VANISHING_POINT.y)
		var top_x: float = lerpf(VANISHING_POINT.x, bx, t_top)
		draw_line(Vector2(roundf(top_x), y_top), Vector2(roundf(bx), y_bot), GROUT_DARK, 1.0, false)

	# ARENA_BOUNDS 地面可交互边界四角镶边
	_draw_arena_bounds_brackets(VfxSpace.ARENA_BOUNDS)

	# DEFAULT_TARGET_POS 处 0.5 压扁比校准椭圆标尺（r=48 & r=96）
	var center: Vector2 = VfxSpace.DEFAULT_TARGET_POS
	_draw_pixel_ellipse(center, VfxSpace.circle_to_ground_ellipse(48.0), ELLIPSE_INNER_COL, 36, true)
	_draw_pixel_ellipse(center, VfxSpace.circle_to_ground_ellipse(96.0), ELLIPSE_OUTER_COL, 48, true)
	draw_line(center + Vector2(-4.0, 0.0), center + Vector2(5.0, 0.0), CENTER_TICK_COL, 1.0, false)
	draw_line(center + Vector2(0.0, -2.0), center + Vector2(0.0, 3.0), CENTER_TICK_COL, 1.0, false)


func _draw_pixel_moon(center: Vector2) -> void:
	var r: int = 12
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var d2: int = dx * dx + dy * dy
			if d2 <= r * r:
				var c: Color = MOON_SHADE_COL if (dx > 5 or dy > 6) else MOON_COL
				draw_rect(Rect2(center.x + float(dx), center.y + float(dy), 1.0, 1.0), c, true)


func _draw_arena_bounds_brackets(bounds: Rect2) -> void:
	var x0: float = bounds.position.x
	var y0: float = bounds.position.y
	var x1: float = bounds.end.x
	var y1: float = bounds.end.y
	var len_x: float = 14.0
	var len_y: float = 8.0
	# 四角 L 形暗青石标线
	draw_line(Vector2(x0, y0), Vector2(x0 + len_x, y0), BOUNDS_COL, 1.0, false)
	draw_line(Vector2(x0, y0), Vector2(x0, y0 + len_y), BOUNDS_COL, 1.0, false)
	draw_line(Vector2(x1 - len_x, y0), Vector2(x1, y0), BOUNDS_COL, 1.0, false)
	draw_line(Vector2(x1, y0), Vector2(x1, y0 + len_y), BOUNDS_COL, 1.0, false)
	draw_line(Vector2(x0, y1), Vector2(x0 + len_x, y1), BOUNDS_COL, 1.0, false)
	draw_line(Vector2(x0, y1 - len_y), Vector2(x0, y1), BOUNDS_COL, 1.0, false)
	draw_line(Vector2(x1 - len_x, y1), Vector2(x1, y1), BOUNDS_COL, 1.0, false)
	draw_line(Vector2(x1, y1 - len_y), Vector2(x1, y1), BOUNDS_COL, 1.0, false)
	# 极微弱边框底线
	var faint: Color = Color(BOUNDS_COL.r, BOUNDS_COL.g, BOUNDS_COL.b, 0.25)
	draw_rect(bounds, faint, false, 1.0)


func _draw_pixel_ellipse(center: Vector2, semi: Vector2, col: Color, segments: int, dashed: bool) -> void:
	for i: int in range(segments):
		if dashed and (i & 1) == 1:
			continue
		var a0: float = (float(i) / float(segments)) * TAU
		var a1: float = (float(i + 1) / float(segments)) * TAU
		var p0: Vector2 = (center + Vector2(cos(a0) * semi.x, sin(a0) * semi.y)).round()
		var p1: Vector2 = (center + Vector2(cos(a1) * semi.x, sin(a1) * semi.y)).round()
		draw_line(p0, p1, col, 1.0, false)
