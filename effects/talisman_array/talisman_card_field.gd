class_name TalismanCardField
extends RefCounted

## 镇妖符阵 68 道雨符 + 1 道主镇符 + 69 处地面微涟漪 MultiMesh 管理器
## 严格遵循 2.5D Y-Sort 分层与黄金角叶序分布，无每帧节点分配。

const CARD_COUNT: int = 68
const RIPPLE_CAPACITY: int = 69
const MASTER_RIPPLE_IDX: int = 68
const ELLIPSE_RX: float = 86.0
const ELLIPSE_RY: float = ELLIPSE_RX * VfxSpace.GROUND_Y_SCALE
const CENTER_EXCL_RX: float = 16.0
const CENTER_EXCL_RY: float = CENTER_EXCL_RX * VfxSpace.GROUND_Y_SCALE
const SPLIT_Y: float = 2.0
const GOLDEN_ANGLE: float = 2.399963229728653
const RAIN_SPAWN_MIN: float = 0.60
const RAIN_SPAWN_MAX: float = 2.14
const FALL_DURATION: float = 0.22
const FALL_HEIGHT: float = 182.0
const RIPPLE_DURATION: float = 0.20
const FLASH_DURATION: float = 0.04
const BOUNCE_DURATION: float = 0.067
const DISSOLVE_START: float = 2.84
const DISSOLVE_END: float = 3.36
const MASTER_DROP_START: float = 2.36
const MASTER_SLAM_TIME: float = 2.46
const MASTER_START_Y: float = -205.0
const MASTER_LAND_Y: float = 2.0
const MASTER_DISSOLVE_START: float = 2.88
const MASTER_DISSOLVE_END: float = 3.40
const MASTER_RIPPLE_DURATION: float = 0.38
const MASTER_RIPPLE_RADIUS_PX: float = 42.0
const OFFSCREEN_XFORM: Transform2D = Transform2D(0.0, Vector2.ZERO, 0.0, Vector2(-9999.0, -9999.0))
const HIDDEN_CUSTOM: Color = Color(0.0, 0.0, 1.0, 0.0)
const HIDDEN_COLOR: Color = Color(0.0, 0.0, 0.0, 0.0)

var _back_color_mm: MultiMesh = null
var _back_light_mm: MultiMesh = null
var _front_color_mm: MultiMesh = null
var _front_light_mm: MultiMesh = null
var _ripples_mm: MultiMesh = null
var _master_color_rect: ColorRect = null
var _master_light_rect: ColorRect = null
var _master_beam_pivot: Node2D = null
var _master_beam_mat: ShaderMaterial = null
var _master_color_mat: ShaderMaterial = null
var _master_light_mat: ShaderMaterial = null
var _back_slots: Array[Dictionary] = []
var _front_slots: Array[Dictionary] = []
var _seed: int = 101
var _visible_back: int = 0
var _visible_front: int = 0
var _first_land_pos: Vector2 = Vector2.ZERO
var _first_tilt: float = 0.0


## 绑定视觉层节点并构建共享 2D ArrayMesh 与 MultiMesh 缓冲
func bind_nodes(
	back_color: MultiMeshInstance2D, back_light: MultiMeshInstance2D,
	front_color: MultiMeshInstance2D, front_light: MultiMeshInstance2D,
	ripples_light: MultiMeshInstance2D, master_color: ColorRect,
	master_light: ColorRect, master_beam_pivot: Node2D, master_beam_rect: TextureRect
) -> void:
	_master_color_rect = master_color
	_master_light_rect = master_light
	_master_beam_pivot = master_beam_pivot
	_master_color_mat = master_color.material as ShaderMaterial if is_instance_valid(master_color) else null
	_master_light_mat = master_light.material as ShaderMaterial if is_instance_valid(master_light) else null
	_master_beam_mat = master_beam_rect.material as ShaderMaterial if is_instance_valid(master_beam_rect) else null

	var card_mesh: ArrayMesh = _build_quad_mesh(Vector2(-5.5, -20.0), Vector2(5.5, 0.0))
	var ripple_semi: Vector2 = VfxSpace.circle_to_ground_ellipse(24.0)
	var ripple_mesh: ArrayMesh = _build_quad_mesh(-ripple_semi, ripple_semi)
	_back_color_mm = _configure_mmi(back_color, card_mesh, CARD_COUNT)
	_back_light_mm = _configure_mmi(back_light, card_mesh, CARD_COUNT)
	_front_color_mm = _configure_mmi(front_color, card_mesh, CARD_COUNT)
	_front_light_mm = _configure_mmi(front_light, card_mesh, CARD_COUNT)
	_ripples_mm = _configure_mmi(ripples_light, ripple_mesh, RIPPLE_CAPACITY)
	setup_seed(_seed)
	reset_all()


## 按确定性种子生成黄金角叶序符位并拆分为后景/前景两组 Y 排序队列
func setup_seed(base_seed: int) -> void:
	_seed = maxi(1, absi(base_seed))
	var rng: RandomNumberGenerator = VFXSeed.create_rng(_seed, &"talisman_card_field")
	var raw_slots: Array[Dictionary] = []
	var order: Array[int] = []
	for i: int in range(CARD_COUNT):
		var land_pos: Vector2 = _sample_slot_position(i, rng)
		var norm_d: float = clampf(Vector2(land_pos.x / ELLIPSE_RX, land_pos.y / ELLIPSE_RY).length(), 0.0, 1.0)
		var tilt_rad: float = (-1.0 if rng.randf() < 0.5 else 1.0) * deg_to_rad(rng.randf_range(8.0, 20.0))
		raw_slots.append({
			"land_pos": land_pos, "tilt_rad": tilt_rad, "card_seed": rng.randf(),
			"dissolve_delay": clampf(1.0 - norm_d, 0.0, 1.0) * 0.18,
			"ripple_idx": i, "ripple_max_r": rng.randf_range(10.5, 15.0),
			"spawn_t": RAIN_SPAWN_MIN, "impact_t": RAIN_SPAWN_MIN + FALL_DURATION,
		})
		order.append(i)

	# Fisher-Yates 洗牌分配落下时刻，避免空间顺序螺旋规律感
	for i: int in range(CARD_COUNT - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	var span: float = RAIN_SPAWN_MAX - RAIN_SPAWN_MIN
	for rank: int in range(CARD_COUNT):
		var frac: float = float(rank) / float(maxi(1, CARD_COUNT - 1))
		var st: float = clampf(RAIN_SPAWN_MIN + frac * span + rng.randf_range(-0.015, 0.015), RAIN_SPAWN_MIN, RAIN_SPAWN_MAX)
		raw_slots[order[rank]]["spawn_t"] = st
		raw_slots[order[rank]]["impact_t"] = st + FALL_DURATION

	_back_slots.clear()
	_front_slots.clear()
	for slot: Dictionary in raw_slots:
		if (slot["land_pos"] as Vector2).y <= SPLIT_Y:
			_back_slots.append(slot)
		else:
			_front_slots.append(slot)
	var sort_y: Callable = func(a: Dictionary, b: Dictionary) -> bool:
		return (a["land_pos"] as Vector2).y < (b["land_pos"] as Vector2).y
	_back_slots.sort_custom(sort_y)
	_front_slots.sort_custom(sort_y)
	if not raw_slots.is_empty():
		_first_land_pos = raw_slots[0]["land_pos"] as Vector2
		_first_tilt = float(raw_slots[0]["tilt_rad"])


## 按时间轴更新全部雨符、主镇符及地面微涟漪 MultiMesh 状态
func update(elapsed: float) -> void:
	_visible_back = _update_group(_back_slots, _back_color_mm, _back_light_mm, elapsed)
	_visible_front = _update_group(_front_slots, _front_color_mm, _front_light_mm, elapsed)
	_update_master(elapsed)


## 清空并隐藏全部 MultiMesh 实例与主镇符
func reset_all() -> void:
	_clear_mm(_back_color_mm, CARD_COUNT)
	_clear_mm(_back_light_mm, CARD_COUNT)
	_clear_mm(_front_color_mm, CARD_COUNT)
	_clear_mm(_front_light_mm, CARD_COUNT)
	_clear_mm(_ripples_mm, RIPPLE_CAPACITY)
	_visible_back = 0
	_visible_front = 0
	if is_instance_valid(_master_color_rect):
		_master_color_rect.visible = false
	if is_instance_valid(_master_light_rect):
		_master_light_rect.visible = false
	if is_instance_valid(_master_beam_pivot):
		_master_beam_pivot.visible = false
	if _master_beam_mat != null:
		_master_beam_mat.set_shader_parameter(&"beam_alpha", 0.0)


## 供校验与调试脚本读取当前符阵布局快照
func get_debug_snapshot() -> Dictionary:
	return {
		"card_count": CARD_COUNT, "visible_back": _visible_back,
		"visible_front": _visible_front, "seed": _seed,
		"first_land_pos": _first_land_pos, "first_tilt": _first_tilt,
	}


func _update_group(slots: Array[Dictionary], color_mm: MultiMesh, light_mm: MultiMesh, elapsed: float) -> int:
	if color_mm == null or light_mm == null:
		return 0
	color_mm.visible_instance_count = slots.size()
	light_mm.visible_instance_count = slots.size()
	var charge_ramp: float = _smoothstep(2.40, 2.52, elapsed)
	var active_count: int = 0

	for i: int in range(slots.size()):
		var s: Dictionary = slots[i]
		var spawn_t: float = float(s["spawn_t"])
		var impact_t: float = float(s["impact_t"])
		var land_pos: Vector2 = s["land_pos"] as Vector2
		var tilt_rad: float = float(s["tilt_rad"])
		var card_seed: float = float(s["card_seed"])
		var ripple_idx: int = int(s["ripple_idx"])

		if elapsed < spawn_t:
			_write_card(color_mm, light_mm, i, OFFSCREEN_XFORM, HIDDEN_CUSTOM, HIDDEN_COLOR)
			_write_ripple(ripple_idx, OFFSCREEN_XFORM, Color.BLACK)
		elif elapsed < impact_t:
			var u: float = clampf((elapsed - spawn_t) / FALL_DURATION, 0.0, 1.0)
			var start_pos: Vector2 = land_pos + Vector2(sin(tilt_rad), -cos(tilt_rad)) * FALL_HEIGHT
			var pos: Vector2 = start_pos.lerp(land_pos, u * u)
			_write_card(color_mm, light_mm, i, Transform2D(tilt_rad, Vector2(1.0, 1.18), 0.0, pos), Color(card_seed, 0.0, 0.0, 0.22 + 0.14 * u), Color(0.0, 1.0, 0.0, 1.0))
			_write_ripple(ripple_idx, OFFSCREEN_XFORM, Color.BLACK)
			active_count += 1
		else:
			var dt_hit: float = elapsed - impact_t
			var d_t0: float = DISSOLVE_START + float(s["dissolve_delay"])
			var dissolve: float = clampf((elapsed - d_t0) / maxf(0.20, DISSOLVE_END - d_t0), 0.0, 1.0) if elapsed >= d_t0 else 0.0
			if dissolve >= 0.999:
				_write_card(color_mm, light_mm, i, OFFSCREEN_XFORM, HIDDEN_CUSTOM, HIDDEN_COLOR)
				_write_ripple(ripple_idx, OFFSCREEN_XFORM, Color.BLACK)
				continue
			var settle_y: float = 2.0 * (1.0 - clampf(dt_hit / BOUNCE_DURATION, 0.0, 1.0))
			var norm_d: float = clampf(Vector2(land_pos.x / ELLIPSE_RX, land_pos.y / ELLIPSE_RY).length(), 0.0, 1.0)
			var wave_t: float = 2.52 + norm_d * 0.14
			var wave_flash: float = clampf(1.0 - (elapsed - wave_t) / 0.075, 0.0, 1.0) if (elapsed >= wave_t and elapsed <= wave_t + 0.075) else 0.0
			var flash: float = maxf(1.0 if dt_hit < FLASH_DURATION else 0.0, wave_flash)
			var charge: float = lerpf(0.22 + 0.14 * sin(elapsed * 7.5 + card_seed * TAU), 1.0, charge_ramp)
			_write_card(color_mm, light_mm, i, Transform2D(tilt_rad, Vector2.ONE, 0.0, land_pos + Vector2(0.0, settle_y)), Color(card_seed, flash, dissolve, charge), Color(0.14, 0.0, 0.0, 1.0))
			active_count += 1
			if dt_hit < RIPPLE_DURATION:
				var r_max: float = float(s["ripple_max_r"])
				var r_scale: float = r_max / 24.0
				_write_ripple(ripple_idx, Transform2D(0.0, Vector2(r_scale, r_scale), 0.0, land_pos), Color(clampf(dt_hit / RIPPLE_DURATION, 0.0, 1.0), r_max, card_seed, 1.0))
			else:
				_write_ripple(ripple_idx, OFFSCREEN_XFORM, Color.BLACK)
	return active_count


func _update_master(elapsed: float) -> void:
	if not is_instance_valid(_master_color_rect) or not is_instance_valid(_master_light_rect):
		return
	if elapsed < MASTER_DROP_START or elapsed >= MASTER_DISSOLVE_END:
		_master_color_rect.visible = false
		_master_light_rect.visible = false
		if is_instance_valid(_master_beam_pivot):
			_master_beam_pivot.visible = false
		if _master_beam_mat != null:
			_master_beam_mat.set_shader_parameter(&"beam_alpha", 0.0)
		_write_ripple(MASTER_RIPPLE_IDX, OFFSCREEN_XFORM, Color.BLACK)
		return

	var pos_y: float = MASTER_LAND_Y
	var embed_clip: float = 0.10
	var fall_stretch: float = 0.0
	var flash: float = 0.0
	var dissolve: float = 0.0
	var charge: float = 0.90
	if elapsed < MASTER_SLAM_TIME:
		var u: float = clampf((elapsed - MASTER_DROP_START) / (MASTER_SLAM_TIME - MASTER_DROP_START), 0.0, 1.0)
		pos_y = lerpf(MASTER_START_Y, MASTER_LAND_Y, u * u)
		embed_clip = 0.0
		fall_stretch = 1.0
		flash = 0.25
		charge = 0.95
		if is_instance_valid(_master_beam_pivot):
			_master_beam_pivot.visible = true
			_master_beam_pivot.position = Vector2(0.0, pos_y - 10.0).round()
			_master_beam_pivot.scale = Vector2(lerpf(0.65, 1.15, u), 1.0)
		if _master_beam_mat != null:
			_master_beam_mat.set_shader_parameter(&"beam_alpha", lerpf(0.35, 0.95, u))
		_write_ripple(MASTER_RIPPLE_IDX, OFFSCREEN_XFORM, Color.BLACK)
	else:
		var dt_s: float = elapsed - MASTER_SLAM_TIME
		pos_y = MASTER_LAND_Y + 3.0 * (1.0 - clampf(dt_s / BOUNCE_DURATION, 0.0, 1.0))
		flash = maxf(1.0 if dt_s < FLASH_DURATION else 0.0, clampf(1.0 - (elapsed - 2.52) / 0.10, 0.0, 1.0) if (elapsed >= 2.52 and elapsed <= 2.62) else 0.0)
		charge = lerpf(1.0, 0.55, clampf((elapsed - 2.65) / 0.35, 0.0, 1.0)) if elapsed >= 2.65 else 1.0
		dissolve = clampf((elapsed - MASTER_DISSOLVE_START) / (MASTER_DISSOLVE_END - MASTER_DISSOLVE_START), 0.0, 1.0) if elapsed >= MASTER_DISSOLVE_START else 0.0
		if is_instance_valid(_master_beam_pivot):
			_master_beam_pivot.visible = elapsed < 2.56
			if _master_beam_pivot.visible:
				var bu: float = clampf(dt_s / 0.10, 0.0, 1.0)
				_master_beam_pivot.position = Vector2(0.0, MASTER_LAND_Y).round()
				_master_beam_pivot.scale = Vector2(lerpf(1.10, 0.15, bu), 1.0)
				if _master_beam_mat != null:
					_master_beam_mat.set_shader_parameter(&"beam_alpha", lerpf(0.95, 0.0, bu))
			elif _master_beam_mat != null:
				_master_beam_mat.set_shader_parameter(&"beam_alpha", 0.0)
		if dt_s < MASTER_RIPPLE_DURATION:
			_write_ripple(MASTER_RIPPLE_IDX, Transform2D(0.0, Vector2(1.75, 1.75), 0.0, Vector2(0.0, MASTER_LAND_Y)), Color(clampf(dt_s / MASTER_RIPPLE_DURATION, 0.0, 1.0), MASTER_RIPPLE_RADIUS_PX, 0.77, 1.0))
		else:
			_write_ripple(MASTER_RIPPLE_IDX, OFFSCREEN_XFORM, Color.BLACK)

	var master_pos: Vector2 = Vector2(-13.0, pos_y - 44.0).round()
	_master_color_rect.visible = true
	_master_light_rect.visible = true
	_master_color_rect.position = master_pos
	_master_light_rect.position = master_pos
	var custom: Color = Color(0.37, flash, dissolve, charge)
	var meta: Color = Color(embed_clip, fall_stretch, 1.0, 1.0)
	if _master_color_mat != null:
		_master_color_mat.set_shader_parameter(&"single_custom", custom)
		_master_color_mat.set_shader_parameter(&"single_meta", meta)
	if _master_light_mat != null:
		_master_light_mat.set_shader_parameter(&"single_custom", custom)
		_master_light_mat.set_shader_parameter(&"single_meta", meta)


func _sample_slot_position(idx: int, rng: RandomNumberGenerator) -> Vector2:
	var base_r: float = lerpf(0.28, 0.95, sqrt((float(idx) + 0.5) / float(CARD_COUNT)))
	var theta: float = float(idx) * GOLDEN_ANGLE + rng.randf_range(-0.14, 0.14)
	var r: float = clampf(base_r + rng.randf_range(-0.03, 0.03), 0.26, 0.96)
	var pos: Vector2 = Vector2(cos(theta) * ELLIPSE_RX * r, sin(theta) * ELLIPSE_RY * r)
	if pow(pos.x / CENTER_EXCL_RX, 2.0) + pow(pos.y / CENTER_EXCL_RY, 2.0) < 1.0:
		var ang: float = theta if pos.length_squared() < 0.001 else pos.angle()
		pos = Vector2(cos(ang) * (CENTER_EXCL_RX + 6.0), sin(ang) * (CENTER_EXCL_RY + 4.0))
	var norm_d: float = Vector2(pos.x / ELLIPSE_RX, pos.y / ELLIPSE_RY).length()
	if norm_d > 0.96:
		pos /= (norm_d / 0.96)
	return pos.round()


func _configure_mmi(mmi: MultiMeshInstance2D, mesh: ArrayMesh, capacity: int) -> MultiMesh:
	if not is_instance_valid(mmi):
		return null
	mmi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mmi.multimesh = mm
	return mm


func _clear_mm(mm: MultiMesh, capacity: int) -> void:
	if mm == null:
		return
	for i: int in range(capacity):
		mm.set_instance_transform_2d(i, OFFSCREEN_XFORM)
		mm.set_instance_color(i, HIDDEN_COLOR)
		mm.set_instance_custom_data(i, HIDDEN_CUSTOM)
	mm.visible_instance_count = 0


func _write_card(color_mm: MultiMesh, light_mm: MultiMesh, idx: int, xform: Transform2D, custom: Color, meta: Color) -> void:
	color_mm.set_instance_transform_2d(idx, xform)
	color_mm.set_instance_custom_data(idx, custom)
	color_mm.set_instance_color(idx, meta)
	light_mm.set_instance_transform_2d(idx, xform)
	light_mm.set_instance_custom_data(idx, custom)
	light_mm.set_instance_color(idx, meta)


func _write_ripple(idx: int, xform: Transform2D, custom: Color) -> void:
	if _ripples_mm == null or idx < 0 or idx >= RIPPLE_CAPACITY:
		return
	_ripples_mm.visible_instance_count = RIPPLE_CAPACITY
	_ripples_mm.set_instance_transform_2d(idx, xform)
	_ripples_mm.set_instance_color(idx, Color.WHITE)
	_ripples_mm.set_instance_custom_data(idx, custom)


static func _build_quad_mesh(p_min: Vector2, p_max: Vector2) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([p_min, Vector2(p_max.x, p_min.y), p_max, Vector2(p_min.x, p_max.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
