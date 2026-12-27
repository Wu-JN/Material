class_name KnightRigSolver
extends RefCounted

## 3D 投影骑士骨架解算器（移植自 pixelfx rig.gd / poses.gd）
## 仅用于 common/stage_actor/ 公共特效调试舞台施法者，正式游戏导出时随 common/arena/ 一并剔除。
## 坐标系约定：
## - 外部 Pose 字典使用屏幕语义（x 右、y 负为上，脚底 (0, 0)）
## - 内部解算空间使用右手 3D（x 右、y 上、z 朝向观众）

const DEG: float = PI / 180.0

const M: Dictionary = {
	"pelvis": 19.7, "spine1": 2.8, "spine2": 4.6,
	"shoulder_up": 2.5, "shoulder_out": 5.9, "neck_up": 4.0, "head_up": 3.1,
	"hip_down": 1.1, "hip_out": 2.8, "thigh": 8.6, "shin": 8.3,
	"upper": 7.6, "fore": 7.4, "turn": 36.0 * DEG,
}

const STAND: Dictionary = {
	"lean": 0.0, "crouch": 0.0, "yaw": 0.0,
	"fx": -3.0, "fy": -15.0, "bx": 5.0, "by": -15.0,
	"ffx": -2.0, "ffy": -4.0, "fbx": 3.0, "fby": -4.0,
}

const READY: Dictionary = {
	"crouch": 3.0, "fx": 11.0, "fy": -21.0, "bx": 9.0, "by": -21.0, "ffx": 7.0, "fbx": -7.0,
}

const PART: Dictionary = {
	"pelvis": 1, "waist": 2, "chest": 3, "neck": 4, "head": 5, "face": 6,
	"upperN": 7, "elbowN": 8, "foreN": 9, "handN": 10,
	"upperF": 11, "elbowF": 12, "foreF": 13, "handF": 14,
	"thighN": 15, "kneeN": 16, "shinN": 17, "footN": 18,
	"thighF": 19, "kneeF": 20, "shinF": 21, "footF": 22,
	"weapon": 23, "offWeapon": 24,
}

const WEAPONS: Dictionary = {
	"sword": {"two": -4.4}, "greatsword": {"two": -4.8}, "dagger": {},
	"spear": {"two": -12.0}, "hammer": {"two": -7.0}, "scythe": {"two": -11.0},
	"claw": {}, "bow": {"across": true}, "pistol": {"across": true},
	"launcher": {"two": -9.0}, "handle": {},
}


static func rot_y(angle: float) -> Basis:
	return Basis(Vector3.UP, angle)


static func rot_z(angle: float) -> Basis:
	return Basis(Vector3.BACK, angle)


static func merge_pose(base: Dictionary, over: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate()
	for k in over:
		if over[k] != null:
			out[k] = over[k]
	return out


static func _f(d: Dictionary, key: String, fallback: float) -> float:
	if d.has(key) and d[key] != null:
		return float(d[key])
	return fallback


static func _b(d: Dictionary, key: String, fallback: bool = false) -> bool:
	if d.has(key) and d[key] != null:
		return bool(d[key])
	return fallback


## 双骨解析 IK（返回 { joint, end, u, v }）
static func ik(a: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Dictionary:
	var to: Vector3 = target - a
	var dist: float = to.length()
	var reach: float = l1 + l2 - 0.02
	if dist < 0.0001:
		to = Vector3(0.0, -0.01, 0.0)
		dist = 0.01
	if dist > reach:
		to = to * (reach / dist)
		dist = reach
	var u: Vector3 = to / dist
	var along: float = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h: float = sqrt(maxf(0.0, l1 * l1 - along * along))
	var v: Vector3 = pole - u * pole.dot(u)
	if v.length() < 0.0001:
		v = u.cross(Vector3.BACK).normalized()
	else:
		v = v.normalized()
	return {
		"joint": a + u * along + v * h,
		"end": a + to,
		"u": u,
		"v": v,
	}


static func bone_frame(a: Vector3, b: Vector3, pole: Vector3) -> Dictionary:
	var x_axis: Vector3 = (b - a).normalized()
	var y_axis: Vector3 = pole - x_axis * pole.dot(x_axis)
	if y_axis.length() < 0.0001:
		y_axis = x_axis.cross(Vector3.BACK).normalized()
	else:
		y_axis = y_axis.normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis)
	return {"t": a, "R": Basis(x_axis, y_axis, z_axis)}


static func _hip_at(pelvis: Vector3, rp: Basis, side_sign: float) -> Vector3:
	return pelvis + rp * Vector3(0.0, -float(M["hip_down"]), side_sign * float(M["hip_out"]))


static func _pick_shoulder(chest: Vector3, rc: Basis, side_sign: float, target: Vector3) -> Vector3:
	var base: Vector3 = chest + rc * Vector3(0.0, float(M["shoulder_up"]), side_sign * float(M["shoulder_out"]))
	var to: Vector3 = target - base
	var dist: float = to.length()
	if dist < 0.0001:
		return base
	return base + (to / dist) * minf(1.8, maxf(0.0, dist - 11.0) * 0.35)


static func _arm_pole(side_sign: float, target: Vector3, shoulder: Vector3, has_hold: bool, hold_dir: Vector3) -> Vector3:
	var up: float = clampf((target.y - shoulder.y + 2.0) / 10.0, 0.0, 1.0)
	var base: Vector3 = Vector3(-0.55 + up * 1.1, -1.0 + up * 0.9, side_sign * (0.45 + up * 0.5))
	if not has_hold:
		return base
	var u: Vector3 = (target - shoulder).normalized()
	var base_unit: Vector3 = base.normalized()
	var x_ref: Vector3 = u.cross(Vector3(0.3, 1.0, 0.2)).normalized()
	if x_ref.length() < 0.0001:
		x_ref = Vector3.RIGHT
	var y_ref: Vector3 = u.cross(x_ref)
	var best: Vector3 = base
	var best_cost: float = INF
	var upper_len: float = float(M["upper"])
	var fore_len: float = float(M["fore"])
	for i in range(16):
		var a: float = (float(i) / 16.0) * TAU
		var v: Vector3 = x_ref * cos(a) + y_ref * sin(a)
		var arm: Dictionary = ik(shoulder, target, upper_len, fore_len, v)
		var joint_p: Vector3 = arm["joint"] as Vector3
		var end_p: Vector3 = arm["end"] as Vector3
		var f_dir: Vector3 = (end_p - joint_p).normalized()
		var cost: float = absf(f_dir.dot(hold_dir)) * 0.7 + (1.0 - base_unit.dot(v)) * 0.55
		if cost < best_cost:
			best_cost = cost
			best = v
	return best


## 解算完整 3D 骨架
static func solve(pose: Dictionary) -> Dictionary:
	var q: Dictionary = merge_pose(STAND, pose)
	var lean: float = _f(q, "lean", 0.0)
	var crouch: float = _f(q, "crouch", 0.0)
	var weapon_name: String = String(q["weapon"]) if q.has("weapon") and q["weapon"] != null else ""
	var off_name: String = String(q["offWeapon"]) if q.has("offWeapon") and q["offWeapon"] != null else ""
	var has_w: bool = WEAPONS.has(weapon_name)
	var has_ow: bool = WEAPONS.has(off_name)
	var w_info: Dictionary = (WEAPONS[weapon_name] as Dictionary) if has_w else {}

	var sa: float = _f(q, "sa", 0.0)
	var wl: float = _f(q, "wl", 1.0)
	var axis_z: float = sqrt(maxf(0.0, 1.0 - wl * wl)) * _f(q, "wz", 1.0)
	var axis: Vector3 = Vector3(cos(sa) * wl, -sin(sa) * wl, axis_z)
	var side_vec: Vector3 = Vector3(-sin(sa), -cos(sa), 0.0)
	var two: bool = _b(q, "two", false) and has_w
	var near_z: float = _f(q, "fz", 3.0 if two else 4.5)

	var fx: float = _f(q, "fx", -3.0)
	var fy: float = _f(q, "fy", -15.0)
	var bx: float = _f(q, "bx", 5.0)
	var by: float = _f(q, "by", -15.0)
	var fwd: float = (fx - float(STAND["fx"])) / 24.0
	var far_fwd: float = 0.0 if two else (bx - float(STAND["bx"])) / 22.0
	var base_turn: float = float(M["turn"])
	var turn: float = base_turn + (-44.0 * DEG * minf(1.0, fwd) if fwd >= 0.0 else 28.0 * DEG * minf(1.0, -fwd * 1.8))
	turn += (34.0 * DEG * minf(1.0, far_fwd) if far_fwd > 0.0 else 0.0) + _f(q, "twist", 0.0) * 4.0 * DEG
	if q.has("turn") and q["turn"] != null:
		turn = float(q["turn"])

	var hip_turn: float = base_turn + (turn - base_turn) * 0.45
	var tilt: float = atan2(lean, 13.0)
	var rp: Basis = rot_z(-tilt * 0.25) * rot_y(-hip_turn)
	var rc: Basis = rot_z(-tilt) * rot_y(-turn)

	var ankle_n: Vector3 = Vector3(_f(q, "ffx", -2.0), -_f(q, "ffy", -4.0) - 1.8, _f(q, "fzz", 2.4))
	var ankle_f: Vector3 = Vector3(_f(q, "fbx", 3.0), -_f(q, "fby", -4.0) - 1.8, _f(q, "bzz", -2.4))
	var pelvis: Vector3 = Vector3(lean * 0.2, float(M["pelvis"]) - crouch, 0.0)
	var max_leg: float = (float(M["thigh"]) + float(M["shin"])) * 0.995
	var checks: Array[Dictionary] = [
		{"s": 1.0, "a": ankle_n},
		{"s": -1.0, "a": ankle_f},
	]
	for item in checks:
		var hip_p: Vector3 = _hip_at(pelvis, rp, float(item["s"]))
		var ank_p: Vector3 = item["a"] as Vector3
		var dx: float = hip_p.x - ank_p.x
		var dz: float = hip_p.z - ank_p.z
		var flat: float = dx * dx + dz * dz
		if flat < max_leg * max_leg:
			var top_y: float = ank_p.y + sqrt(max_leg * max_leg - flat)
			if hip_p.y > top_y:
				pelvis.y -= (hip_p.y - top_y)

	var waist: Vector3 = pelvis + Vector3(sin(tilt * 0.45) * float(M["spine1"]), cos(tilt * 0.45) * float(M["spine1"]), 0.0)
	var chest: Vector3 = waist + Vector3(sin(tilt) * float(M["spine2"]), cos(tilt) * float(M["spine2"]), 0.0)
	var neck: Vector3 = chest + rc * Vector3(0.0, float(M["neck_up"]), 0.0)
	var head_turn: float = base_turn * 0.9 + (turn - base_turn) * 0.35
	var nod: float = tilt * 0.35 + _f(q, "hy", 0.0) * 7.0 * DEG
	var roll: float = _f(q, "hx", 0.0) * 7.0 * DEG
	var rh: Basis = rot_z(-nod - roll) * rot_y(-head_turn)
	var head: Vector3 = neck + rh * Vector3(0.15, float(M["head_up"]), 0.0)

	var near_t: Vector3 = Vector3(fx, -fy, near_z)
	var far_t: Vector3
	if two:
		far_t = near_t + axis * _f(w_info, "two", -4.4)
	else:
		far_t = Vector3(bx, -by, _f(q, "bz", 5.5 if _b(q, "armsFront", false) else -4.5))

	var s_n: Vector3 = _pick_shoulder(chest, rc, 1.0, near_t)
	var s_f: Vector3 = _pick_shoulder(chest, rc, -1.0, far_t)
	var hold_n: Vector3 = side_vec if _b(w_info, "across", false) else axis
	var hold_f: Vector3 = Vector3.ZERO
	var has_hold_f: bool = false
	if two:
		hold_f = hold_n
		has_hold_f = true
	elif has_ow:
		var sb: float = _f(q, "sb", PI)
		hold_f = Vector3(cos(sb), -sin(sb), 0.0)
		has_hold_f = true

	var arm_n: Dictionary = ik(s_n, near_t, float(M["upper"]), float(M["fore"]), _arm_pole(1.0, near_t, s_n, has_w, hold_n))
	var arm_f: Dictionary = ik(s_f, far_t, float(M["upper"]), float(M["fore"]), _arm_pole(-1.0, far_t, s_f, has_hold_f, hold_f))
	var hip_n: Vector3 = _hip_at(pelvis, rp, 1.0)
	var hip_f: Vector3 = _hip_at(pelvis, rp, -1.0)
	var leg_n: Dictionary = ik(hip_n, ankle_n, float(M["thigh"]), float(M["shin"]), rp * Vector3(1.0, 0.0, 0.35))
	var leg_f: Dictionary = ik(hip_f, ankle_f, float(M["thigh"]), float(M["shin"]), rp * Vector3(1.0, 0.0, -0.35))

	var f_n_ang: float = hip_turn * 0.6 + 8.0 * DEG
	var f_f_ang: float = hip_turn * 0.6 - 8.0 * DEG
	var foot_n_r: Basis = rot_y(-atan2(sin(f_n_ang), cos(f_n_ang))) * rot_z(-55.0 * DEG if _b(q, "toeF", false) else 0.0)
	var foot_f_r: Basis = rot_y(-atan2(sin(f_f_ang), cos(f_f_ang))) * rot_z(-55.0 * DEG if _b(q, "toeB", false) else 0.0)

	var bones: Dictionary = {
		"pelvis": {"t": pelvis, "R": rp},
		"waist": {"t": waist, "R": rot_z(-tilt * 0.6) * rot_y(-(turn + hip_turn) * 0.5)},
		"chest": {"t": chest, "R": rc},
		"head": {"t": head, "R": rh},
		"neck": {"t": neck, "R": rh},
		"upperN": bone_frame(s_n, arm_n["joint"] as Vector3, arm_n["v"] as Vector3),
		"foreN": bone_frame(arm_n["joint"] as Vector3, arm_n["end"] as Vector3, arm_n["v"] as Vector3),
		"upperF": bone_frame(s_f, arm_f["joint"] as Vector3, arm_f["v"] as Vector3),
		"foreF": bone_frame(arm_f["joint"] as Vector3, arm_f["end"] as Vector3, arm_f["v"] as Vector3),
		"thighN": bone_frame(hip_n, leg_n["joint"] as Vector3, leg_n["v"] as Vector3),
		"shinN": bone_frame(leg_n["joint"] as Vector3, leg_n["end"] as Vector3, leg_n["v"] as Vector3),
		"thighF": bone_frame(hip_f, leg_f["joint"] as Vector3, leg_f["v"] as Vector3),
		"shinF": bone_frame(leg_f["joint"] as Vector3, leg_f["end"] as Vector3, leg_f["v"] as Vector3),
		"footN": {"t": leg_n["end"] as Vector3, "R": foot_n_r},
		"footF": {"t": leg_f["end"] as Vector3, "R": foot_f_r},
	}
	return {
		"B": bones,
		"weapon": weapon_name,
		"off_weapon": off_name,
		"q": q,
		"axis": axis,
		"side": side_vec,
		"armN": arm_n,
		"armF": arm_f,
		"legN": leg_n,
		"legF": leg_f,
		"sN": s_n,
		"sF": s_f,
		"hipN": hip_n,
		"hipF": hip_f,
		"turn": turn,
	}


static func turn_all(solved: Dictionary, angle: float) -> void:
	var r: Basis = rot_y(-angle)
	var bones: Dictionary = solved["B"] as Dictionary
	for k in bones:
		var f: Dictionary = bones[k] as Dictionary
		f["t"] = r * (f["t"] as Vector3)
		f["R"] = r * (f["R"] as Basis)
	for key in ["armN", "armF", "legN", "legF"]:
		var limb: Dictionary = solved[key] as Dictionary
		limb["joint"] = r * (limb["joint"] as Vector3)
		limb["end"] = r * (limb["end"] as Vector3)
	for key in ["sN", "sF", "hipN", "hipF", "axis", "side"]:
		solved[key] = r * (solved[key] as Vector3)


static func whole_yaw(q: Dictionary) -> float:
	var face_val: int = int(q["face"]) if q.has("face") and q["face"] != null else 1
	return _f(q, "yaw", 0.0) + (PI if face_val == -1 else 0.0)


## 返回关节点屏幕局部坐标字典（x 右、y 下，脚底 (0, 0)）
static func skeleton(pose: Dictionary) -> Dictionary:
	var solved: Dictionary = solve(pose)
	var q: Dictionary = solved["q"] as Dictionary
	var wyaw: float = whole_yaw(q)
	if not is_zero_approx(wyaw):
		turn_all(solved, wyaw)
	var b: Dictionary = solved["B"] as Dictionary
	var head_f: Dictionary = b["head"] as Dictionary
	var fn_f: Dictionary = b["footN"] as Dictionary
	var ff_f: Dictionary = b["footF"] as Dictionary
	var arm_n: Dictionary = solved["armN"] as Dictionary
	var arm_f: Dictionary = solved["armF"] as Dictionary
	var leg_n: Dictionary = solved["legN"] as Dictionary
	var leg_f: Dictionary = solved["legF"] as Dictionary

	var raw_pts: Dictionary = {
		"pelvis": (b["pelvis"] as Dictionary)["t"] as Vector3,
		"waist": (b["waist"] as Dictionary)["t"] as Vector3,
		"chest": (b["chest"] as Dictionary)["t"] as Vector3,
		"neck": (b["neck"] as Dictionary)["t"] as Vector3,
		"head": head_f["t"] as Vector3,
		"crown": (head_f["t"] as Vector3) + (head_f["R"] as Basis) * Vector3(0.0, 3.3, 0.0),
		"shoulderN": solved["sN"] as Vector3,
		"elbowN": arm_n["joint"] as Vector3,
		"handN": arm_n["end"] as Vector3,
		"shoulderF": solved["sF"] as Vector3,
		"elbowF": arm_f["joint"] as Vector3,
		"handF": arm_f["end"] as Vector3,
		"hipN": solved["hipN"] as Vector3,
		"kneeN": leg_n["joint"] as Vector3,
		"ankleN": leg_n["end"] as Vector3,
		"toeN": (fn_f["t"] as Vector3) + (fn_f["R"] as Basis) * Vector3(4.6, -1.1, 0.0),
		"hipF": solved["hipF"] as Vector3,
		"kneeF": leg_f["joint"] as Vector3,
		"ankleF": leg_f["end"] as Vector3,
		"toeF": (ff_f["t"] as Vector3) + (ff_f["R"] as Basis) * Vector3(4.6, -1.1, 0.0),
	}
	var out: Dictionary = {}
	for k in raw_pts:
		var p: Vector3 = raw_pts[k] as Vector3
		out[k] = Vector2(p.x, -p.y)
	return out


## 检测手臂是否够不到目标坐标（返回差值像素）
static func shortfall(pose: Dictionary) -> float:
	var solved: Dictionary = solve(pose)
	var q: Dictionary = solved["q"] as Dictionary
	var arm_n: Dictionary = solved["armN"] as Dictionary
	var arm_f: Dictionary = solved["armF"] as Dictionary
	var end_n: Vector3 = arm_n["end"] as Vector3
	var end_f: Vector3 = arm_f["end"] as Vector3
	var near: float = end_n.distance_to(Vector3(_f(q, "fx", -3.0), -_f(q, "fy", -15.0), end_n.z))
	var far: float = 0.0 if _b(q, "two", false) else end_f.distance_to(Vector3(_f(q, "bx", 5.0), -_f(q, "by", -15.0), end_f.z))
	return maxf(near, far)


static func lerp_pose(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var out: Dictionary = merge_pose(STAND, a)
	var target: Dictionary = merge_pose(STAND, b)
	for k in target:
		var v: Variant = target[k]
		if (v is int or v is float):
			if out.has(k) and (out[k] is int or out[k] is float):
				out[k] = lerpf(float(out[k]), float(v), u)
			else:
				out[k] = float(v)
	for k in ["hx", "hy", "lean", "crouch"]:
		if (not target.has(k) or target[k] == null) and out.has(k) and (out[k] is int or out[k] is float):
			out[k] = lerpf(float(out[k]), 0.0, u)
	if (not target.has("wl") or target["wl"] == null) and out.has("wl") and (out["wl"] is int or out["wl"] is float):
		out["wl"] = lerpf(float(out["wl"]), 1.0, u)
	return out


static func _ease(how: String, u: float) -> float:
	match how:
		"out":
			return 1.0 - (1.0 - u) * (1.0 - u)
		"in":
			return u * u
		"line":
			return u
	return u * u * (3.0 - 2.0 * u)


## 按 12 FPS 步进插值关键帧轨道（[t, pose, how?]），脚底位移 x/y 保持平滑
static func pose_at(track: Array, t: float) -> Dictionary:
	if track.is_empty():
		return STAND.duplicate()
	var first: Array = track[0] as Array
	if t <= float(first[0]):
		return (first[1] as Dictionary).duplicate()
	for i in range(track.size() - 1):
		var cur: Array = track[i] as Array
		var nxt: Array = track[i + 1] as Array
		var t0: float = float(cur[0])
		var t1: float = float(nxt[0])
		if t >= t1:
			continue
		var pose_a: Dictionary = cur[1] as Dictionary
		var pose_b: Dictionary = nxt[1] as Dictionary
		var how: String = String(nxt[2]) if nxt.size() > 2 and nxt[2] != null else "smooth"
		if how == "snap":
			return pose_a.duplicate()
		var span: float = maxf(0.0001, t1 - t0)
		var stepped: float = t0 + floorf((t - t0) * 12.0 + 1e-6) / 12.0
		var out: Dictionary = lerp_pose(pose_a, pose_b, _ease(how, clampf((stepped - t0) / span, 0.0, 1.0)))
		var u_smooth: float = _ease(how, clampf((t - t0) / span, 0.0, 1.0))
		out["x"] = lerpf(_f(pose_a, "x", 0.0), _f(pose_b, "x", 0.0), u_smooth)
		out["y"] = lerpf(_f(pose_a, "y", 0.0), _f(pose_b, "y", 0.0), u_smooth)
		return out
	var last: Array = track[track.size() - 1] as Array
	return (last[1] as Dictionary).duplicate()


static func is_held(track: Array, t: float) -> bool:
	if track.is_empty():
		return true
	var first: Array = track[0] as Array
	var last: Array = track[track.size() - 1] as Array
	if t >= float(last[0]) or t < float(first[0]):
		return true
	for i in range(track.size() - 1):
		var cur: Array = track[i] as Array
		var nxt: Array = track[i + 1] as Array
		if t >= float(nxt[0]):
			continue
		if float(nxt[0]) - float(cur[0]) <= 0.4:
			return false
		var a: Dictionary = merge_pose(STAND, cur[1] as Dictionary)
		var b: Dictionary = merge_pose(STAND, nxt[1] as Dictionary)
		for k in ["fx", "fy", "bx", "by", "crouch", "lean", "x", "y"]:
			if absf(_f(a, k, 0.0) - _f(b, k, 0.0)) >= 1.5:
				return false
		return true
	return true


## 内置常用施法/攻击姿态预设轨道（t=0 为释放帧，负值为前摇）
static func build_preset_track(preset_name: StringName, windup: float = 0.25, recovery: float = 0.40) -> Array:
	var w: float = maxf(0.08, windup)
	var r: float = maxf(0.12, recovery)
	match preset_name:
		&"cast_fire":
			var gather: Dictionary = merge_pose(READY, {"crouch": 4.0, "lean": -4.0, "fx": -5.0, "fy": -24.0, "bx": 6.0, "by": -22.0, "armsFront": true, "turn": 0.9})
			var release: Dictionary = merge_pose(READY, {"crouch": 3.0, "lean": 5.0, "fx": 16.0, "fy": -24.0, "bx": 13.0, "by": -23.0, "ffx": 10.0, "fbx": -8.0, "ghost": true})
			return [[-w, READY], [-w * 0.35, gather], [0.0, release, "snap"], [r * 0.45, release], [r, READY]]
		&"cast_staff":
			var base: Dictionary = merge_pose(READY, {"weapon": "spear", "two": true, "fx": 10.0, "fy": -20.0, "sa": -1.35})
			var raise: Dictionary = merge_pose(base, {"crouch": 2.0, "lean": -3.0, "fx": 6.0, "fy": -33.0, "sa": -1.55, "ghost": false})
			var slam: Dictionary = merge_pose(base, {"crouch": 5.0, "lean": 4.0, "fx": 15.0, "fy": -18.0, "sa": -1.15, "ghost": true})
			return [[-w, base], [-w * 0.28, raise], [0.0, slam, "snap"], [r * 0.5, slam], [r, base]]
		&"sword_slash":
			var guard: Dictionary = merge_pose(READY, {"weapon": "sword", "fx": 12.0, "fy": -19.0, "sa": -0.75})
			var cock: Dictionary = merge_pose(guard, {"crouch": 4.0, "lean": -4.0, "fx": -9.0, "fy": -33.0, "sa": -2.7, "bx": 9.0, "by": -22.0, "armsFront": true})
			var cut: Dictionary = merge_pose(guard, {"crouch": 4.0, "lean": 5.0, "fx": 24.0, "fy": -19.0, "sa": 0.6, "ffx": 13.0, "fbx": -10.0, "ghost": true})
			return [[-w, guard], [-w * 0.35, cock], [0.04, cut, "snap"], [r * 0.5, cut], [r, guard]]
		&"heavy_slam":
			var guard: Dictionary = merge_pose(READY, {"weapon": "hammer", "two": true, "fx": 10.0, "fy": -20.0, "sa": 1.1})
			var up: Dictionary = merge_pose(guard, {"crouch": 1.0, "lean": -5.0, "fx": -4.0, "fy": -35.0, "sa": 2.4})
			var smash: Dictionary = merge_pose(guard, {"crouch": 6.0, "lean": 6.0, "fx": 18.0, "fy": -14.0, "sa": -0.35, "ffx": 12.0, "fbx": -10.0, "ghost": true})
			return [[-w, guard], [-w * 0.3, up], [0.03, smash, "snap"], [r * 0.55, smash], [r, guard]]
		_:
			return [[0.0, READY.duplicate()]]
