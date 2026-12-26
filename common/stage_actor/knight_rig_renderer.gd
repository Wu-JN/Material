class_name KnightRigRenderer
extends RefCounted

## 3D 投影骑士深度缓冲像素光栅化器（移植自 pixelfx rig.gd）
## 输出紧凑裁剪的 ImageTexture（Nearest 锁死），并提供静态缓存与树退出自动清理。

const BW: int = 180
const BH: int = 160
const OX: int = 90
const OY: int = 128
const MAX_CACHE_ENTRIES: int = 512

const INK_COLOR: Color = Color("#0e0c14")
const SEAM_COLOR: Color = Color("#2a2b33")
const MARK_COLOR: Color = Color("#f53cd1")
const SHELL_COLORS: Array[Color] = [Color("#e4e6ec"), Color("#b6b9c3"), Color("#868995"), Color("#5c5e6a")]
const CORE_COLORS: Array[Color] = [Color("#6e707c"), Color("#4b4d58"), Color("#34353f"), Color("#34353f")]

static var _light_dir: Vector3 = Vector3(-0.55, 0.72, 0.5).normalized()
static var _cache: Dictionary = {}
static var _cleanup_hooked: bool = false

var _zb: PackedFloat32Array = PackedFloat32Array()
var _tone: PackedFloat32Array = PackedFloat32Array()
var _part: PackedInt32Array = PackedInt32Array()
var _mat: PackedInt32Array = PackedInt32Array()
var _col: PackedColorArray = PackedColorArray()
var _touched: Array[int] = []
var _clip_body: bool = false
var _clip_weapon: bool = false


func _init() -> void:
	var n: int = BW * BH
	_zb.resize(n)
	_tone.resize(n)
	_part.resize(n)
	_mat.resize(n)
	_col.resize(n)


## 按姿态缓存并获取渲染结果：{ "texture": ImageTexture, "offset": Vector2, "joints": Dictionary, "size": Vector2i }
static func get_pose_sprite(pose: Dictionary) -> Dictionary:
	_ensure_cleanup_hook()
	var key: String = _pose_cache_key(pose)
	if _cache.has(key):
		return _cache[key] as Dictionary
	if _cache.size() >= MAX_CACHE_ENTRIES:
		_cache.clear()
	var renderer: KnightRigRenderer = KnightRigRenderer.new()
	var result: Dictionary = renderer.render_pose(pose)
	_cache[key] = result
	return result


## 清空姿态纹理缓存（退出场景树或调试重载时调用）
static func clear_cache() -> void:
	_cache.clear()


static func _ensure_cleanup_hook() -> void:
	if _cleanup_hooked:
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_cleanup_hooked = true
	tree.root.tree_exiting.connect(func() -> void:
		_cache.clear()
		_cleanup_hooked = false,
		CONNECT_ONE_SHOT
	)


static func _pose_cache_key(p: Dictionary) -> String:
	var air_prefix: String = "air," if (p.has("y") and p["y"] != null and float(p["y"]) < -0.5) else ""
	var keys: Array = p.keys()
	keys.sort()
	var s: String = air_prefix
	for k_var in keys:
		var k: String = String(k_var)
		var v: Variant = p[k_var]
		if v == null or k == "x" or k == "y" or k == "ghost":
			continue
		if v is int or v is float:
			var val: int = int(roundf(float(v) * 20.0)) if k in ["sa", "sb", "wl", "yaw", "turn"] else int(roundf(float(v)))
			s += "%s%d," % [k, val]
		else:
			s += "%s%s," % [k, str(v)]
	return s


## 光栅化单个姿态到紧凑 ImageTexture（脚底精确对齐本地 (0, 0)）
func render_pose(pose: Dictionary) -> Dictionary:
	var solved: Dictionary = KnightRigSolver.solve(pose)
	var q: Dictionary = solved["q"] as Dictionary
	var wyaw: float = KnightRigSolver.whole_yaw(q)
	if not is_zero_approx(wyaw):
		KnightRigSolver.turn_all(solved, wyaw)

	var in_air: bool = q.has("y") and q["y"] != null and float(q["y"]) < -0.5
	_clip_body = not in_air
	_clip_weapon = not in_air
	_draw_body(solved)
	_clip_body = false

	var arm_n: Dictionary = solved["armN"] as Dictionary
	var arm_f: Dictionary = solved["armF"] as Dictionary
	var hand_n: Vector3 = arm_n["end"] as Vector3
	var hand_f: Vector3 = arm_f["end"] as Vector3
	var weapon_name: String = String(solved["weapon"])
	var off_name: String = String(solved["off_weapon"])
	var plot_cb: Callable = Callable(self, "_plot_weapon_pixel")

	if not weapon_name.is_empty():
		KnightRigWeapons.draw_weapon(
			weapon_name,
			hand_n,
			solved["axis"] as Vector3,
			solved["side"] as Vector3,
			int(KnightRigSolver.PART["weapon"]),
			q,
			hand_f,
			plot_cb
		)
	if not off_name.is_empty():
		var sb: float = float(q["sb"]) if q.has("sb") and q["sb"] != null else PI
		var ax: Vector3 = Vector3(cos(sb), -sin(sb), 0.0)
		var sd: Vector3 = Vector3(-sin(sb), -cos(sb), 0.0)
		if not is_zero_approx(wyaw):
			var r_yaw: Basis = KnightRigSolver.rot_y(-wyaw)
			ax = r_yaw * ax
			sd = r_yaw * sd
		KnightRigWeapons.draw_weapon(
			off_name,
			hand_f,
			ax,
			sd,
			int(KnightRigSolver.PART["offWeapon"]),
			q,
			hand_f,
			plot_cb
		)
	_clip_weapon = false

	var result: Dictionary = _finish_to_texture(solved)
	result["joints"] = KnightRigSolver.skeleton(pose)
	return result


func _plot(idx: int, z: float, tone_val: float, part_id: int, mat_id: int, color: Color) -> void:
	if idx < 0 or idx >= BW * BH:
		return
	if _part[idx] == 0:
		_touched.append(idx)
	elif z <= _zb[idx]:
		return
	_zb[idx] = z
	_tone[idx] = tone_val
	_part[idx] = part_id
	_mat[idx] = mat_id
	_col[idx] = color


func _plot_weapon_pixel(pos: Vector3, part_id: int, color: Color) -> void:
	var wx: int = int(roundf(pos.x))
	var wy: int = int(roundf(pos.y))
	if _clip_weapon and wy < 0:
		return
	var row: int = OY - wy
	var col: int = OX + wx
	if col < 0 or col >= BW or row < 0 or row >= BH:
		return
	_plot(row * BW + col, pos.z + 0.05, 2.0, part_id, 2, color)


func _sphere(center: Vector3, radius: float, part_id: int, mat_id: int) -> void:
	var x0: int = int(floorf(center.x - radius))
	var x1: int = int(ceilf(center.x + radius))
	var y0: int = int(floorf(center.y - radius))
	var y1: int = int(ceilf(center.y + radius))
	var r2: float = radius * radius
	for wy in range(y0, y1 + 1):
		if _clip_body and float(wy) < 1.5:
			continue
		var row: int = OY - wy
		if row < 0 or row >= BH:
			continue
		var dy: float = float(wy) - center.y
		for wx in range(x0, x1 + 1):
			var col: int = OX + wx
			if col < 0 or col >= BW:
				continue
			var dx: float = float(wx) - center.x
			var d2: float = dx * dx + dy * dy
			if d2 > r2:
				continue
			var dz: float = sqrt(maxf(0.0, r2 - d2))
			var n: Vector3 = Vector3(dx, dy, dz) / radius
			_plot(row * BW + col, center.z + dz, n.dot(_light_dir), part_id, mat_id, Color.BLACK)


func _sweep(a: Vector3, b: Vector3, ra: float, rb: float, part_id: int, mat_id: int, bulge: float = 0.0) -> void:
	var steps: int = maxi(2, ceili(a.distance_to(b) / 0.4))
	for s in range(steps + 1):
		var u: float = float(s) / float(steps)
		var r: float = ra + (rb - ra) * u + bulge * sin(u * PI)
		_sphere(a.lerp(b, u), r, part_id, mat_id)


func _ellipsoid(center: Vector3, rot_b: Basis, radii: Vector3, part_id: int, mat_id: int) -> void:
	var big: float = maxf(radii.x, maxf(radii.y, radii.z))
	var x0: int = int(floorf(center.x - big))
	var x1: int = int(ceilf(center.x + big))
	var y0: int = int(floorf(center.y - big))
	var y1: int = int(ceilf(center.y + big))
	var d_mat: Basis = Basis(
		Vector3(1.0 / (radii.x * radii.x), 0.0, 0.0),
		Vector3(0.0, 1.0 / (radii.y * radii.y), 0.0),
		Vector3(0.0, 0.0, 1.0 / (radii.z * radii.z))
	)
	var a_mat: Basis = rot_b * d_mat * rot_b.transposed()
	var qa: float = a_mat.z.z
	for wy in range(y0, y1 + 1):
		if _clip_body and float(wy) < 1.5:
			continue
		var row: int = OY - wy
		if row < 0 or row >= BH:
			continue
		var dy: float = float(wy) - center.y
		for wx in range(x0, x1 + 1):
			var col: int = OX + wx
			if col < 0 or col >= BW:
				continue
			var dx: float = float(wx) - center.x
			var qb: float = 2.0 * (a_mat.z.x * dx + a_mat.z.y * dy)
			var qc: float = a_mat.x.x * dx * dx + 2.0 * a_mat.y.x * dx * dy + a_mat.y.y * dy * dy - 1.0
			var disc: float = qb * qb - 4.0 * qa * qc
			if disc < 0.0:
				continue
			var dz: float = (-qb + sqrt(disc)) / (2.0 * qa)
			var n: Vector3 = (a_mat * Vector3(dx, dy, dz)).normalized()
			_plot(row * BW + col, center.z + dz, n.dot(_light_dir), part_id, mat_id, Color.BLACK)


func _draw_body(solved: Dictionary) -> void:
	var b: Dictionary = solved["B"] as Dictionary
	var parts: Dictionary = KnightRigSolver.PART
	var pelv: Dictionary = b["pelvis"] as Dictionary
	var chest: Dictionary = b["chest"] as Dictionary
	var neck: Dictionary = b["neck"] as Dictionary
	var head: Dictionary = b["head"] as Dictionary
	var pelv_t: Vector3 = pelv["t"] as Vector3
	var pelv_r: Basis = pelv["R"] as Basis
	var chest_t: Vector3 = chest["t"] as Vector3
	var chest_r: Basis = chest["R"] as Basis
	var head_t: Vector3 = head["t"] as Vector3
	var head_r: Basis = head["R"] as Basis
	var neck_t: Vector3 = neck["t"] as Vector3

	_ellipsoid(pelv_t + pelv_r * Vector3(0.0, -0.2, 0.0), pelv_r, Vector3(2.9, 2.6, 4.2), int(parts["pelvis"]), 0)
	_sweep(pelv_t, chest_t, 3.0, 3.3, int(parts["waist"]), 1)
	_ellipsoid(chest_t + chest_r * Vector3(0.2, 0.9, 0.0), chest_r, Vector3(3.4, 4.2, 5.5), int(parts["chest"]), 0)
	_sweep(neck_t, neck_t + head_r * Vector3(0.0, 1.6, 0.0), 1.25, 1.15, int(parts["neck"]), 1)
	_ellipsoid(head_t, head_r, Vector3(3.0, 3.3, 2.8), int(parts["head"]), 0)
	_ellipsoid(head_t + head_r * Vector3(0.85, -0.45, 0.0), head_r, Vector3(2.4, 2.7, 2.35), int(parts["face"]), 0)

	_draw_arm(solved["armN"] as Dictionary, solved["sN"] as Vector3, int(parts["upperN"]), int(parts["elbowN"]), int(parts["foreN"]), int(parts["handN"]))
	_draw_arm(solved["armF"] as Dictionary, solved["sF"] as Vector3, int(parts["upperF"]), int(parts["elbowF"]), int(parts["foreF"]), int(parts["handF"]))
	_draw_leg(b["footN"] as Dictionary, solved["legN"] as Dictionary, solved["hipN"] as Vector3, int(parts["thighN"]), int(parts["kneeN"]), int(parts["shinN"]), int(parts["footN"]))
	_draw_leg(b["footF"] as Dictionary, solved["legF"] as Dictionary, solved["hipF"] as Vector3, int(parts["thighF"]), int(parts["kneeF"]), int(parts["shinF"]), int(parts["footF"]))


func _draw_arm(arm: Dictionary, shoulder: Vector3, up: int, el: int, fo: int, ha: int) -> void:
	var joint: Vector3 = arm["joint"] as Vector3
	var end_p: Vector3 = arm["end"] as Vector3
	_sphere(shoulder, 2.5, up, 0)
	_sweep(shoulder, joint, 2.1, 1.6, up, 0)
	_sphere(joint, 1.45, el, 1)
	_sweep(joint, end_p, 1.6, 1.2, fo, 0, 0.15)
	_sphere(end_p, 1.9, ha, 0)


func _draw_leg(foot_f: Dictionary, leg: Dictionary, hip: Vector3, th: int, kn: int, sh: int, fo: int) -> void:
	var joint: Vector3 = leg["joint"] as Vector3
	var end_p: Vector3 = leg["end"] as Vector3
	var ft: Vector3 = foot_f["t"] as Vector3
	var fr: Basis = foot_f["R"] as Basis
	_sweep(hip, joint, 3.2, 2.2, th, 0)
	_sphere(joint, 1.9, kn, 1)
	_sweep(joint, end_p, 2.15, 1.4, sh, 0, 0.4)
	_sweep(ft + fr * Vector3(-1.5, -0.6, 0.0), ft + fr * Vector3(4.6, -1.1, 0.0), 1.7, 1.25, fo, 0)


static func _tone_of(val: float, part_id: int) -> int:
	var t: int = 0 if val > 0.8 else (1 if val > 0.42 else (2 if val > 0.08 else 3))
	var dim: int = 1 if (part_id >= 11 and part_id <= 14) or (part_id >= 19 and part_id <= 22) else 0
	return mini(3, t + dim)


func _finish_to_texture(solved: Dictionary) -> Dictionary:
	var total: int = BW * BH
	var tones: Dictionary = {}
	for idx in _touched:
		tones[idx] = _tone_of(_tone[idx], _part[idx])

	# 消除单像素孤立色阶噪点
	for idx in _touched:
		if _mat[idx] == 2:
			continue
		var cur_t: int = int(tones[idx])
		var votes: Array[int] = [0, 0, 0, 0]
		var same: bool = false
		for d in [-1, 1, -BW, BW]:
			var j: int = idx + int(d)
			if j < 0 or j >= total or _part[j] != _part[idx] or not tones.has(j):
				continue
			var u: int = int(tones[j])
			votes[u] += 1
			if u == cur_t:
				same = true
		if not same and (votes[0] > 0 or votes[1] > 0 or votes[2] > 0 or votes[3] > 0):
			tones[idx] = votes.find(votes.max())

	for idx in _touched:
		if _mat[idx] == 2:
			continue
		var ti: int = int(tones[idx])
		_col[idx] = CORE_COLORS[ti] if _mat[idx] == 1 else SHELL_COLORS[ti]

	# 部件交界处按深度差区分柔和接缝与硬描边
	var marks: Dictionary = {}
	for idx in _touched:
		for d in [1, BW]:
			var j: int = idx + int(d)
			if j < 0 or j >= total or _part[j] == 0 or _part[j] == _part[idx]:
				continue
			var far_idx: int = idx if _zb[idx] < _zb[j] else j
			var dz: float = absf(_zb[idx] - _zb[j])
			var is_steel: bool = _mat[idx] == 2 or _mat[j] == 2
			if _mat[far_idx] == 2 and dz < 1.0:
				continue
			if is_steel or dz > 2.2:
				marks[far_idx] = INK_COLOR
			elif not marks.has(far_idx):
				marks[far_idx] = SEAM_COLOR
	for idx_var in marks:
		_col[int(idx_var)] = marks[idx_var] as Color

	# 胸口朝向标记点
	var bones: Dictionary = solved["B"] as Dictionary
	var chest: Dictionary = bones["chest"] as Dictionary
	var chest_r: Basis = chest["R"] as Basis
	var chest_at: Vector3 = (chest["t"] as Vector3) + chest_r * Vector3(3.0, 1.6, -1.8)
	if (chest_r * Vector3.RIGHT).z > 0.15:
		var cr: int = OY - int(roundf(chest_at.y))
		var cc: int = OX + int(roundf(chest_at.x))
		if cc >= 0 and cc < BW and cr >= 0 and cr < BH:
			var ci: int = cr * BW + cc
			if _part[ci] == int(KnightRigSolver.PART["chest"]):
				_col[ci] = MARK_COLOR

	# 1px 外轮廓描边并计算紧凑裁剪框
	var outline: Dictionary = {}
	for idx in _touched:
		for d in [-1, 1, -BW, BW]:
			var j: int = idx + int(d)
			if j >= 0 and j < total and _part[j] == 0 and not outline.has(j):
				outline[j] = true

	var x0: int = 100000
	var y0: int = 100000
	var x1: int = -100000
	var y1: int = -100000
	for idx in _touched:
		var lx: int = (idx % BW) - OX
		var ly: int = int(floorf(float(idx) / float(BW))) - OY
		x0 = mini(x0, lx)
		x1 = maxi(x1, lx)
		y0 = mini(y0, ly)
		y1 = maxi(y1, ly)
	for idx_var in outline:
		var idx: int = int(idx_var)
		var lx: int = (idx % BW) - OX
		var ly: int = int(floorf(float(idx) / float(BW))) - OY
		x0 = mini(x0, lx)
		x1 = maxi(x1, lx)
		y0 = mini(y0, ly)
		y1 = maxi(y1, ly)

	var img_w: int = maxi(1, x1 - x0 + 1)
	var img_h: int = maxi(1, y1 - y0 + 1)
	var img: Image = Image.create_empty(img_w, img_h, false, Image.FORMAT_RGBA8)
	for idx in _touched:
		var lx: int = (idx % BW) - OX
		var ly: int = int(floorf(float(idx) / float(BW))) - OY
		img.set_pixel(lx - x0, ly - y0, _col[idx])
	for idx_var in outline:
		var idx: int = int(idx_var)
		var lx: int = (idx % BW) - OX
		var ly: int = int(floorf(float(idx) / float(BW))) - OY
		img.set_pixel(lx - x0, ly - y0, INK_COLOR)

	for idx in _touched:
		_part[idx] = 0
	_touched.clear()

	return {
		"texture": ImageTexture.create_from_image(img),
		"offset": Vector2(float(x0), float(y0)),
		"size": Vector2i(img_w, img_h),
	}
