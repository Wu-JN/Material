class_name ForgingSparkVisual
extends Node2D

## 供 VFXPool 对象池协议兼容
signal pool_finished(node: Node)

const COL_CORE := Color("#FFF7D6")
const COL_YELLOW := Color("#FFCC33")
const COL_ORANGE := Color("#FF661A")
const COL_RED := Color("#B31B1B")

## 线性拖尾保留时长（秒）：0.24s 在高速迸溅下约形成 35~60px 的锋利拉丝轨迹
@export var trail_duration: float = 0.24
@export var max_trail_points: int = 28

var _trail_points: PackedVector2Array = PackedVector2Array()
var _trail_ages: PackedFloat32Array = PackedFloat32Array()
var _life_ratio: float = 0.0
var _effective_dur: float = 0.24
var _bounce_pos: Vector2 = Vector2.ZERO
var _bounce_flash_timer: float = 0.0
var _flicker_accum: float = 0.0
var _flicker_on: bool = true


func activate_from_pool(data: Dictionary) -> void:
	_trail_points.clear()
	_trail_ages.clear()
	_life_ratio = 0.0
	_effective_dur = trail_duration
	_bounce_pos = Vector2.ZERO
	_bounce_flash_timer = 0.0
	_flicker_accum = 0.0
	_flicker_on = true

	global_position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT

	if data.has("position"):
		var init_pos: Vector2 = data["position"] as Vector2
		var init_vel: Vector2 = data.get("velocity", Vector2.ZERO) as Vector2
		update_spark(init_pos, init_vel, 0.0, 0.0)
	else:
		queue_redraw()


func deactivate_to_pool() -> void:
	_trail_points.clear()
	_trail_ages.clear()
	_life_ratio = 0.0
	_bounce_flash_timer = 0.0
	_flicker_accum = 0.0
	_flicker_on = true
	queue_redraw()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func update_spark(world_pos: Vector2, vel: Vector2, life_ratio: float, delta: float) -> void:
	_life_ratio = clampf(life_ratio, 0.0, 1.0)

	# 生命末段平滑缩短拖尾窗口，让长拖尾自然收回至火头而不是突然消失
	_effective_dur = lerpf(trail_duration, 0.04, smoothstep(0.65, 1.0, _life_ratio))

	for i in range(_trail_ages.size()):
		_trail_ages[i] += delta

	# 首帧根据速度方向补出 8px 初始尾点，确保迸溅第一帧就是明显的锐利直线火花
	if _trail_points.is_empty():
		if vel.length() > 20.0:
			_trail_points.append(world_pos - vel.normalized() * 8.0)
			_trail_ages.append(0.04)
		_trail_points.append(world_pos)
		_trail_ages.append(0.0)
	elif _trail_points[_trail_points.size() - 1].distance_squared_to(world_pos) >= 0.25:
		_trail_points.append(world_pos)
		_trail_ages.append(0.0)

	while _trail_points.size() > 2 and (_trail_ages[0] > _effective_dur or _trail_points.size() > max_trail_points):
		_trail_points.remove_at(0)
		_trail_ages.remove_at(0)

	if _bounce_flash_timer > 0.0:
		_bounce_flash_timer = maxf(_bounce_flash_timer - delta, 0.0)

	# 生命末段（最后 15%）做硬闪烁熄灭效果
	if _life_ratio >= 0.85:
		_flicker_accum += delta
		if _flicker_accum >= 0.04:
			_flicker_accum = 0.0
			_flicker_on = not _flicker_on
	else:
		_flicker_on = true

	queue_redraw()


func trigger_bounce_flash(world_pos: Vector2) -> void:
	_bounce_pos = world_pos
	_bounce_flash_timer = 0.06
	# 强制把撞击反弹顶点写入拖尾，形成锐利的 V 字折返长火花线
	_trail_points.append(world_pos)
	_trail_ages.append(0.0)
	while _trail_points.size() > max_trail_points:
		_trail_points.remove_at(0)
		_trail_ages.remove_at(0)
	queue_redraw()


func _draw() -> void:
	if not _flicker_on or _trail_points.is_empty():
		return

	var count := _trail_points.size()
	var dur := maxf(_effective_dur, 0.01)

	# 1. 绘制明显的线性像素拖尾（无抗锯齿、整数像素坐标）
	if count >= 2:
		for i in range(count - 1):
			var seg_age := (_trail_ages[i] + _trail_ages[i + 1]) * 0.5
			var age_t := clampf(1.0 - seg_age / dur, 0.0, 1.0)
			if age_t <= 0.0:
				continue

			# 尾尖极末段隔段抽空，呈现打铁火花拖尾自然崩碎熄灭的层次感
			if age_t < 0.12 and (i % 2 == 0):
				continue

			var p0 := to_local(_trail_points[i]).round()
			var p1 := to_local(_trail_points[i + 1]).round()
			var col := COL_RED
			var width := 1.0

			if _life_ratio < 0.55:
				if age_t >= 0.72:
					col = COL_CORE
					width = 2.0
				elif age_t >= 0.42:
					col = COL_YELLOW
					width = 2.0
				elif age_t >= 0.18:
					col = COL_ORANGE
					width = 1.0
				else:
					col = COL_RED
					width = 1.0
			elif _life_ratio < 0.85:
				if age_t >= 0.62:
					col = COL_YELLOW
					width = 2.0
				elif age_t >= 0.28:
					col = COL_ORANGE
					width = 1.0
				else:
					col = COL_RED
					width = 1.0
			else:
				col = COL_ORANGE if age_t >= 0.55 else COL_RED
				width = 1.0

			draw_line(p0, p1, col, width, false)

	# 2. 绘制炽亮熔融火头珠体
	var head := to_local(_trail_points[count - 1]).round()
	if _life_ratio < 0.45:
		draw_rect(Rect2(head - Vector2(1.0, 1.0), Vector2(3.0, 3.0)), COL_YELLOW, true)
		draw_rect(Rect2(head, Vector2(2.0, 2.0)), COL_CORE, true)
	elif _life_ratio < 0.78:
		draw_rect(Rect2(head - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), COL_ORANGE, true)
		draw_rect(Rect2(head, Vector2(1.0, 1.0)), COL_YELLOW, true)
	else:
		draw_rect(Rect2(head, Vector2(1.0, 1.0)), COL_ORANGE, true)

	# 3. 撞地/撞墙瞬间绘制 5x5 硬像素十字反弹星芒
	if _bounce_flash_timer > 0.0:
		var bp := to_local(_bounce_pos).round()
		draw_rect(Rect2(bp - Vector2(2.0, 0.0), Vector2(5.0, 1.0)), COL_YELLOW, true)
		draw_rect(Rect2(bp - Vector2(0.0, 2.0), Vector2(1.0, 5.0)), COL_YELLOW, true)
		draw_rect(Rect2(bp, Vector2(1.0, 1.0)), COL_CORE, true)
