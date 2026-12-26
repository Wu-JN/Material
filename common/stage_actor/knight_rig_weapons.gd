class_name KnightRigWeapons
extends RefCounted

## 3D 投影骑士武器绘制器（支持全部 11 种武器，移植自 pixelfx rig.gd）

const STEEL: Dictionary = {
	"hi": Color("#ffffff"),
	"a": Color("#e8edf6"),
	"b": Color("#a4afc6"),
	"d": Color("#68748f"),
	"gold": Color("#ffd84a"),
	"goldD": Color("#b8862a"),
	"grip": Color("#7a3a2a"),
	"gripD": Color("#4a2018"),
	"wood": Color("#8a5a32"),
	"woodD": Color("#5a3820"),
	"dark": Color("#3a3448"),
	"darkD": Color("#262033"),
	"olive": Color("#58663f"),
	"oliveA": Color("#7d8c58"),
	"oliveD": Color("#3a4529"),
}


static func _col(key: String) -> Color:
	return STEEL[key] as Color


static func _plot_along(
	plot_cb: Callable,
	hand: Vector3,
	axis: Vector3,
	side: Vector3,
	normal: Vector3,
	part_id: int,
	i: float,
	k: float,
	color: Color,
	lift: float = 0.0
) -> void:
	var pos: Vector3 = hand + axis * i + side * k + normal * lift
	plot_cb.call(pos, part_id, color)


static func _plot_line(plot_cb: Callable, a: Vector3, b: Vector3, part_id: int, color: Color) -> void:
	var steps: int = maxi(2, ceili(a.distance_to(b) / 0.4))
	for s in range(steps + 1):
		var p: Vector3 = a.lerp(b, float(s) / float(steps))
		plot_cb.call(p, part_id, color)


static func _blade(
	plot_cb: Callable,
	hand: Vector3,
	axis: Vector3,
	side: Vector3,
	normal: Vector3,
	part_id: int,
	from: float,
	length: float,
	width: float
) -> void:
	var hi: Color = _col("hi")
	var mid: Color = _col("a")
	var dark: Color = _col("d")
	var i: float = from
	while i <= from + length + 0.01:
		var r: float = i - from
		var wd: float = maxf(0.0, ((length - r) / 5.0) * width) if r > length - 5.0 else width
		var k: float = -wd
		while k <= wd + 0.01:
			var c: Color = hi if k < -width * 0.4 else (dark if k > width * 0.4 else mid)
			_plot_along(plot_cb, hand, axis, side, normal, part_id, i, k, c)
			k += 0.4
		i += 0.4


static func _haft(
	plot_cb: Callable,
	hand: Vector3,
	axis: Vector3,
	side: Vector3,
	normal: Vector3,
	part_id: int,
	from: float,
	to: float,
	light_c: Color,
	dark_c: Color,
	radius: float = 0.8
) -> void:
	var i: float = from
	while i <= to:
		var k: float = -radius
		while k <= radius + 0.01:
			_plot_along(plot_cb, hand, axis, side, normal, part_id, i, k, dark_c if k > 0.1 else light_c)
			k += 0.4
		i += 0.4


## 将指定武器光栅化进渲染器深度缓冲
static func draw_weapon(
	weapon_name: String,
	hand: Vector3,
	axis: Vector3,
	side: Vector3,
	part_id: int,
	q: Dictionary,
	off_hand: Vector3,
	plot_cb: Callable
) -> void:
	var normal: Vector3 = axis.cross(side)
	var gold: Color = _col("gold")
	var gold_d: Color = _col("goldD")
	var grip: Color = _col("grip")
	var grip_d: Color = _col("gripD")
	var wood: Color = _col("wood")
	var wood_d: Color = _col("woodD")
	var two: bool = q.has("two") and bool(q["two"])

	match weapon_name:
		"sword":
			var end_i: float = -6.5 if two else -2.6
			_haft(plot_cb, hand, axis, side, normal, part_id, end_i, 2.2, grip, grip_d)
			var k: float = -1.4
			while k <= 1.4:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, end_i - 0.4, k, gold)
				k += 0.4
			k = -4.6
			while k <= 4.6:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, 2.6, k, gold_d if absf(k) > 3.8 else gold)
				_plot_along(plot_cb, hand, axis, side, normal, part_id, 3.0, k, gold_d)
				k += 0.4
			_blade(plot_cb, hand, axis, side, normal, part_id, 3.2, 25.0, 2.2)
		"greatsword":
			_haft(plot_cb, hand, axis, side, normal, part_id, -7.2, 2.2, grip, grip_d)
			var k: float = -1.8
			while k <= 1.8:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, -7.6, k, gold)
				k += 0.4
			k = -6.6
			while k <= 6.6:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, 2.6, k, gold_d if absf(k) > 5.6 else gold)
				_plot_along(plot_cb, hand, axis, side, normal, part_id, 3.0, k, gold_d)
				k += 0.4
			_blade(plot_cb, hand, axis, side, normal, part_id, 3.2, 31.0, 3.0)
			var fi: float = 4.0
			while fi <= 28.0:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, fi, 0.0, _col("b"))
				fi += 0.4
		"dagger":
			_haft(plot_cb, hand, axis, side, normal, part_id, -2.4, 1.8, grip, grip_d)
			var k: float = -2.6
			while k <= 2.6:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, 2.2, k, gold_d)
				k += 0.4
			_blade(plot_cb, hand, axis, side, normal, part_id, 2.6, 10.0, 1.3)
		"spear":
			_haft(plot_cb, hand, axis, side, normal, part_id, -18.0, 36.0, wood, wood_d, 0.5)
			_blade(plot_cb, hand, axis, side, normal, part_id, 36.0, 11.0, 2.0)
			var k: float = -2.4
			while k <= 2.4:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, 36.0, k, gold_d)
				k += 0.4
		"hammer":
			for lift in [-0.8, 0.0, 0.8]:
				var hi: float = -10.0
				while hi <= 18.0:
					var hk: float = -0.8
					while hk <= 0.81:
						_plot_along(plot_cb, hand, axis, side, normal, part_id, hi, hk, wood_d if hk > 0.1 else wood, float(lift))
						hk += 0.4
					hi += 0.4
			var bx: float = 18.0
			while bx <= 28.0:
				var bk: float = -9.0
				while bk <= 9.0:
					var face: Color
					if absf(bk) > 7.4:
						face = _col("a") if bk < 0.0 else _col("d")
					elif bx < 20.0:
						face = _col("hi")
					elif bx > 26.4:
						face = _col("d")
					elif absf(bk) < 2.0:
						face = gold
					else:
						face = _col("b")
					_plot_along(plot_cb, hand, axis, side, normal, part_id, bx, bk, face, 4.5)
					_plot_along(plot_cb, hand, axis, side, normal, part_id, bx, bk, face, -4.5)
					if bx < 18.4 or bx > 27.6 or absf(bk) > 8.6:
						var lz: float = -4.0
						while lz <= 4.0:
							var side_c: Color = _col("a") if bk < 0.0 else (_col("d") if bx > 27.6 else _col("b"))
							_plot_along(plot_cb, hand, axis, side, normal, part_id, bx, bk, side_c, lz)
							lz += 0.4
					bk += 0.4
				bx += 0.4
		"scythe":
			_haft(plot_cb, hand, axis, side, normal, part_id, -16.0, 31.0, _col("dark"), _col("darkD"), 0.5)
			var j: float = 0.0
			while j <= 28.0:
				var u: float = j / 28.0
				var wd: float = 3.2 * (1.0 - u) + 0.3
				var base_i: float = 31.5 - u * u * 12.0
				var k: float = -wd
				while k <= wd:
					var c: Color = _col("hi") if k > wd * 0.3 else (_col("d") if k < -wd * 0.4 else _col("b"))
					_plot_along(plot_cb, hand, axis, side, normal, part_id, base_i + k, j + 0.8, c)
					k += 0.4
				j += 0.4
		"claw":
			for q0 in [-2.4, 0.0, 2.4]:
				var ci: float = 2.0
				while ci <= 9.5:
					var u: float = (ci - 2.0) / 7.5
					var k: float = float(q0) + u * u * 1.8
					_plot_along(plot_cb, hand, axis, side, normal, part_id, ci, k, _col("hi") if u > 0.55 else _col("a"))
					if u < 0.6:
						_plot_along(plot_cb, hand, axis, side, normal, part_id, ci, k + 0.8, _col("d"))
					ci += 0.4
		"bow":
			var u: float = -1.0
			while u <= 1.001:
				var k: float = u * 17.0
				var bi: float = 6.0 * (1.0 - u * u) - 1.0
				_plot_along(plot_cb, hand, axis, side, normal, part_id, bi, k, gold_d if absf(u) > 0.85 else wood)
				_plot_along(plot_cb, hand, axis, side, normal, part_id, bi + 0.8, k, wood_d)
				u += 0.025
			var tip_a: Vector3 = hand + axis * -1.0 + side * -17.0
			var tip_b: Vector3 = hand + axis * -1.0 + side * 17.0
			var pulled: bool = q.has("pull") and bool(q["pull"])
			var mid: Vector3 = off_hand if pulled else hand + axis * -1.0
			_plot_line(plot_cb, tip_a, mid, part_id, _col("a"))
			_plot_line(plot_cb, tip_b, mid, part_id, _col("a"))
			if q.has("nocked") and bool(q["nocked"]):
				var tip: Vector3 = hand + axis * 13.0
				_plot_line(plot_cb, mid, tip, part_id, wood)
				var ai: float = 9.0
				while ai <= 13.0:
					var lim: float = (13.0 - ai) * 0.45
					var ak: float = -lim
					while ak <= lim:
						_plot_along(plot_cb, hand, axis, side, normal, part_id, ai, ak, _col("hi"))
						ak += 0.4
					ai += 0.4
		"pistol":
			var pi: float = -1.0
			while pi <= 9.5:
				var pk: float = -4.2
				while pk <= -2.4:
					var c: Color = _col("a") if pk < -3.6 else (_col("d") if pk > -2.9 else _col("b"))
					_plot_along(plot_cb, hand, axis, side, normal, part_id, pi, pk, c)
					pk += 0.4
				pi += 0.4
			pi = -1.2
			while pi <= 1.2:
				var pk2: float = -2.4
				while pk2 <= 2.4:
					_plot_along(plot_cb, hand, axis, side, normal, part_id, pi, pk2, grip_d)
					pk2 += 0.4
				pi += 0.4
			_plot_along(plot_cb, hand, axis, side, normal, part_id, 9.0, -4.6, _col("hi"))
		"launcher":
			var li: float = -14.0
			while li <= 22.0:
				var lk: float = -6.0
				while lk <= -1.0:
					var c: Color
					if lk < -4.8:
						c = _col("oliveA")
					elif lk > -2.2:
						c = _col("oliveD")
					elif absf(li - 3.0) < 1.4:
						c = gold
					else:
						c = _col("olive")
					_plot_along(plot_cb, hand, axis, side, normal, part_id, li, lk, c)
					lk += 0.4
				li += 0.4
			var lk2: float = -6.8
			while lk2 <= -0.2:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, 22.4, lk2, _col("b"))
				_plot_along(plot_cb, hand, axis, side, normal, part_id, -14.4, lk2, _col("d"))
				lk2 += 0.4
		"handle":
			_haft(plot_cb, hand, axis, side, normal, part_id, -2.6, 6.0, grip, grip_d)
			var k: float = -1.6
			while k <= 1.6:
				_plot_along(plot_cb, hand, axis, side, normal, part_id, -3.0, k, gold)
				_plot_along(plot_cb, hand, axis, side, normal, part_id, 6.4, k, gold)
				k += 0.4
