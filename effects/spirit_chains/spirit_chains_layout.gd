class_name SpiritChainsLayout
extends RefCounted

## 天罗锁链确定性布局生成器：3 条地缚锁链 + 4 条天锁长枪（相对 target_world 局部坐标）。

const GROUND_MIN_X: float = 20.0
const GROUND_MAX_X: float = 460.0
const GROUND_MIN_Y: float = VfxSpace.HORIZON_Y + 8.0
const GROUND_MAX_Y: float = 260.0
const SKY_MIN_X: float = 24.0
const SKY_MAX_X: float = 456.0
const SKY_MIN_Y: float = 56.0
const SKY_MAX_Y: float = VfxSpace.HORIZON_Y - 16.0
const GROUND_LAUNCH: Array[float] = [0.45, 0.51, 0.57]
const GROUND_LOCK: Array[float] = [0.56, 0.62, 0.68]
const SKY_LAUNCH: Array[float] = [0.65, 0.73, 0.81, 0.89]
const SKY_LOCK: Array[float] = [0.78, 0.86, 0.94, 1.02]


## 生成 7 条锁链规格（含起止点、时序、倾角、椭圆半轴与镜像处理）
static func build(base_seed: int, target_world: Vector2, flip: bool) -> Array[Dictionary]:
	var rng: RandomNumberGenerator = VFXSeed.create_rng(base_seed, &"layout")
	var specs: Array[Dictionary] = []
	var g_angles: Array[float] = [
		deg_to_rad(158.0 + rng.randf_range(-8.0, 8.0)),
		deg_to_rad(22.0 + rng.randf_range(-8.0, 8.0)),
		deg_to_rad((248.0 if rng.randf() < 0.5 else 292.0) + rng.randf_range(-10.0, 10.0)),
	]
	var g_radii: Array[float] = [
		68.0 + rng.randf_range(-5.0, 5.0),
		68.0 + rng.randf_range(-5.0, 5.0),
		66.0 + rng.randf_range(-4.0, 4.0),
	]
	var g_ellipse: Vector2 = Vector2(26.0, 26.0 * VfxSpace.GROUND_Y_SCALE)
	var g_ellipse_rear: Vector2 = Vector2(22.0, 22.0 * VfxSpace.GROUND_Y_SCALE)
	for i in range(3):
		var raw: Vector2 = Vector2(cos(g_angles[i]) * g_radii[i], sin(g_angles[i]) * g_radii[i] * VfxSpace.GROUND_Y_SCALE)
		var origin: Vector2 = _clamp_local(raw, target_world, GROUND_MIN_X, GROUND_MAX_X, GROUND_MIN_Y, GROUND_MAX_Y)
		var end_pos: Vector2 = Vector2(26.0 + rng.randf_range(-4.0, 4.0), -44.0 + rng.randf_range(-4.0, 4.0)) if i == 0 else (
			Vector2(-26.0 + rng.randf_range(-4.0, 4.0), -42.0 + rng.randf_range(-4.0, 4.0)) if i == 1 else
			Vector2(-origin.x * 0.65, -58.0 + rng.randf_range(-4.0, 4.0))
		)
		specs.append(_make_spec(i, false, i < 2, origin, end_pos, GROUND_LAUNCH[i], GROUND_LOCK[i], 0.11, 0.0, g_ellipse if i < 2 else g_ellipse_rear, Vector2.ZERO, rng))

	var s_offsets: Array[Vector2] = [
		Vector2(-104.0 + rng.randf_range(-8.0, 8.0), -104.0 + rng.randf_range(-6.0, 6.0)),
		Vector2(104.0 + rng.randf_range(-8.0, 8.0), -108.0 + rng.randf_range(-6.0, 6.0)),
		Vector2(-56.0 + rng.randf_range(-6.0, 6.0), -134.0 + rng.randf_range(-6.0, 6.0)),
		Vector2(56.0 + rng.randf_range(-6.0, 6.0), -132.0 + rng.randf_range(-6.0, 6.0)),
	]
	var s_torso: Array[Vector2] = [Vector2(-2.0, -24.0), Vector2(2.0, -24.0), Vector2(2.0, -30.0), Vector2(-2.0, -30.0)]
	var s_ellipse: Vector2 = Vector2(11.0, 21.0)
	for i in range(4):
		var is_front: bool = i < 2
		var origin: Vector2 = _clamp_local(s_offsets[i], target_world, SKY_MIN_X, SKY_MAX_X, SKY_MIN_Y, SKY_MAX_Y)
		var gy: float = (16.0 if is_front else 2.0) + rng.randf_range(-4.0, 4.0)
		var ray: Vector2 = s_torso[i] - origin
		var raw_imp: Vector2 = origin + ray * ((gy - origin.y) / maxf(ray.y, 1.0))
		var imp: Vector2 = _clamp_local(raw_imp, target_world, GROUND_MIN_X, GROUND_MAX_X, GROUND_MIN_Y, GROUND_MAX_Y)
		var dir: Vector2 = (imp - origin).normalized()
		var tilt: float = clampf((dir.x / maxf(absf(dir.y), 1.0)) * 0.35, -0.42, 0.42)
		specs.append(_make_spec(i + 3, true, is_front, origin, imp, SKY_LAUNCH[i], SKY_LOCK[i], 0.13, tilt, s_ellipse, imp, rng))

	if flip:
		for spec in specs:
			var o: Vector2 = spec["origin"] as Vector2
			var e: Vector2 = spec["end_pos"] as Vector2
			var ip: Vector2 = spec["impact_pos"] as Vector2
			spec["origin"] = Vector2(-o.x, o.y)
			spec["end_pos"] = Vector2(-e.x, e.y)
			spec["impact_pos"] = Vector2(-ip.x, ip.y)
			spec["tilt_rad"] = -float(spec["tilt_rad"])
	return specs


static func _make_spec(
	idx: int, is_sky: bool, is_front: bool, origin: Vector2, end_pos: Vector2,
	launch_t: float, lock_t: float, ext_dur: float, tilt: float,
	radii: Vector2, impact_pos: Vector2, rng: RandomNumberGenerator
) -> Dictionary:
	return {
		"index": idx, "is_sky": is_sky, "is_front": is_front,
		"origin": origin, "end_pos": end_pos,
		"launch_time": launch_t, "lock_time": lock_t, "extend_duration": ext_dur,
		"tilt_rad": tilt, "ellipse_radii": radii, "impact_pos": impact_pos,
		"width": 9.0 if is_front else 7.0,
		"depth_shade": 1.0 if is_front else 0.62,
		"phase": rng.randf_range(0.0, TAU),
		"seed_offset": rng.randf_range(0.0, 100.0),
	}


static func _clamp_local(
	local_pos: Vector2, target_world: Vector2,
	min_x: float, max_x: float, min_y: float, max_y: float
) -> Vector2:
	var w: Vector2 = target_world + local_pos
	return Vector2(clampf(w.x, min_x, max_x), clampf(w.y, min_y, max_y)) - target_world
