class_name FlyingSwordUnit
extends Node2D

## 单把御剑纯视觉与确定性 10 状态机单元（全由 elapsed 浮点驱动，解析采样弧形拖尾防锯齿）。

enum State { HIDDEN, DEPLOYING, AIMING, PULLBACK, ATTACKING, BRAKING, HOVERING, RETURN_AIM, RETURNING, DOCKED }

const DEPLOY_STAGGER: float = 0.04
const DEPLOY_DUR: float = 0.16
const AIM_START: float = 0.22
const WINDUP_END: float = 0.55
const LAUNCH_STAGGER: float = 0.16
const PULLBACK_DUR: float = 0.08
const ATTACK_DUR: float = 0.18
const BRAKE_DUR: float = 0.22
const HOVER_END: float = 2.02
const RETURN_STAGGER: float = 0.08
const RET_TURN_DUR: float = 0.10
const RET_HOLD_DUR: float = 0.10
const RET_PREP_DUR: float = RET_TURN_DUR + RET_HOLD_DUR
const RETURN_DUR: float = 0.25
const DISSOLVE_START: float = 3.16
const DISSOLVE_END: float = 3.40
const TIP_OFFSET: float = 14.5
const TRAIL_SAMPLES: int = 12
const TRAIL_LIFE: float = 0.16
const FAN_RADIUS: float = 34.0

@onready var _shadow_pivot: Node2D = $ShadowPivot
@onready var _shadow_rect: ColorRect = $ShadowPivot/ShadowRect
@onready var _trail_mix: Line2D = $TrailMix
@onready var _trail_add: Line2D = $TrailAdd
@onready var _body_pivot: Node2D = $BodyPivot
@onready var _sword_mix: ColorRect = $BodyPivot/SwordMix
@onready var _sword_light: ColorRect = $BodyPivot/SwordLight
@onready var _deploy_beam: ColorRect = $DeployBeam
@onready var _glint_rect: ColorRect = $GlintRect

var _mats: Array[ShaderMaterial] = [] # 0:shadow 1:trailMix 2:trailAdd 3:swordMix 4:swordLight 5:beam 6:glint
var _state: State = State.HIDDEN
var _seed_offset: float = 0.0
var _t: PackedFloat32Array = PackedFloat32Array() # 0:deploy 1:launch 2:hit 3:brake 4:return 5:dock
var _gy: PackedFloat32Array = PackedFloat32Array() # 0:slot 1:target 2:hover
var _pts: PackedVector2Array = PackedVector2Array() # 0:slot 1:p0 2:p1 3:p2 4:q1 5:hover 6:r1 7:ret_dir
var _alpha_fan: float = -PI * 0.5
var _alpha_aim: float = 0.0
var _alpha_launch: float = 0.0
var _alpha_ret_aim: float = PI


func _ready() -> void:
	for it: CanvasItem in [_shadow_rect, _trail_mix, _trail_add, _sword_mix, _sword_light, _deploy_beam, _glint_rect]:
		var m: ShaderMaterial = (it.material as ShaderMaterial).duplicate() as ShaderMaterial if it.material is ShaderMaterial else null
		if m != null: it.material = m
		_mats.append(m)
	_t.resize(6); _gy.resize(3); _pts.resize(8); clear_unit()


func configure(slot_idx: int, launch_idx: int, theta_rad: float, caster_pos: Vector2, target_ground: Vector2, facing: float, base_seed: int, route_bands: Vector3) -> void:
	clear_unit()
	var rng: RandomNumberGenerator = VFXSeed.create_rng(base_seed, StringName("sword_%d" % slot_idx))
	_seed_offset = rng.randf_range(0.0, 100.0)
	var t_l: float = WINDUP_END + float(launch_idx) * LAUNCH_STAGGER
	var t_h: float = t_l + PULLBACK_DUR + ATTACK_DUR
	var t_r: float = HOVER_END + RET_PREP_DUR + float(launch_idx) * RETURN_STAGGER
	_t = PackedFloat32Array([float(slot_idx) * DEPLOY_STAGGER, t_l, t_h, t_h + BRAKE_DUR, t_r, t_r + RETURN_DUR])
	var raw_slot: Vector2 = caster_pos + Vector2(-12.0 * facing + FAN_RADIUS * sin(theta_rad), -24.0 - FAN_RADIUS * cos(theta_rad))
	var slot_pos: Vector2 = Vector2(clampf(raw_slot.x, 22.0, 458.0), clampf(raw_slot.y, 22.0, 246.0))
	var t_air: Vector2 = target_ground + Vector2(0.0, -24.0)
	_gy[0] = clampf(caster_pos.y + 14.0 * sin(theta_rad) * VfxSpace.GROUND_Y_SCALE, VfxSpace.ARENA_BOUNDS.position.y, VfxSpace.ARENA_BOUNDS.end.y)
	_gy[1] = target_ground.y
	_alpha_fan = -PI * 0.5 + theta_rad
	var aim_vec: Vector2 = t_air - slot_pos
	var dir_hat: Vector2 = aim_vec.normalized() if aim_vec.length_squared() > 0.001 else Vector2(facing, 0.0)
	_alpha_aim = dir_hat.angle()
	var p2: Vector2 = t_air + Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-9.0, 7.0))
	var raw_p1: Vector2 = slot_pos.lerp(p2, rng.randf_range(0.28, 0.72)) + Vector2(-dir_hat.y, dir_hat.x) * ((route_bands.x + rng.randf_range(-12.0, 12.0)) * facing)
	var p1: Vector2 = Vector2(clampf(raw_p1.x, 22.0, 458.0), clampf(raw_p1.y, 18.0, minf(_gy[0], _gy[1]) - 8.0))
	var atk_tan0: Vector2 = (p1 - slot_pos).normalized() if (p1 - slot_pos).length_squared() > 0.001 else dir_hat
	var raw_p0: Vector2 = slot_pos - dir_hat.lerp(atk_tan0, 0.45).normalized() * rng.randf_range(12.0, 16.0)
	var p0: Vector2 = Vector2(clampf(raw_p0.x, 20.0, 460.0), clampf(raw_p0.y, 18.0, _gy[0] - 8.0))
	_alpha_launch = (p1 - p0).angle() if (p1 - p0).length_squared() > 0.001 else _alpha_aim
	var hx: float = clampf(target_ground.x + facing * rng.randf_range(44.0, 86.0), 26.0, 454.0)
	_gy[2] = clampf(target_ground.y + rng.randf_range(-20.0, 20.0) * VfxSpace.GROUND_Y_SCALE, VfxSpace.ARENA_BOUNDS.position.y, VfxSpace.ARENA_BOUNDS.end.y)
	var hover_pos: Vector2 = Vector2(hx, clampf(t_air.y + route_bands.z + rng.randf_range(-6.0, 6.0), 26.0, _gy[2] - 20.0))
	var t_exit: Vector2 = (p2 - p1).normalized() if (p2 - p1).length_squared() > 0.001 else dir_hat
	var q1_raw: Vector2 = p2 + t_exit * (rng.randf_range(0.36, 0.56) * (hover_pos - p2).length())
	var q1: Vector2 = Vector2(clampf(q1_raw.x, 18.0, 462.0), clampf(q1_raw.y, 16.0, minf(_gy[1], _gy[2]) - 8.0))
	var ret_vec: Vector2 = slot_pos - hover_pos
	var ret_dir: Vector2 = ret_vec.normalized() if ret_vec.length_squared() > 0.001 else Vector2(-facing, 0.0)
	_alpha_ret_aim = ret_dir.angle()
	var raw_r1: Vector2 = hover_pos.lerp(slot_pos, rng.randf_range(0.26, 0.74)) + Vector2(-ret_dir.y, ret_dir.x) * ((route_bands.y + rng.randf_range(-12.0, 12.0)) * -facing)
	var r1: Vector2 = Vector2(clampf(raw_r1.x, 22.0, 458.0), clampf(raw_r1.y, 18.0, minf(_gy[0], _gy[2]) - 8.0))
	var ret_arr: Vector2 = (slot_pos - r1).normalized() if (slot_pos - r1).length_squared() > 0.001 else ret_dir
	_pts = PackedVector2Array([slot_pos, p0, p1, p2, q1, hover_pos, r1, ret_arr])
	for i in [1, 2, 3, 4, 5, 6]: _sp(i, &"seed_offset", _seed_offset)


func apply_palette(pal: VfxPalette, light_scale: float) -> void:
	var steps: int = maxi(1, pal.get_color_count())
	for m in _mats:
		if m != null:
			pal.apply_to_shader(m)
			m.set_shader_parameter(&"ramp_steps", steps)
	for i in [3, 1]: _sp(i, &"hdr_scale", 1.0)
	_sp(4, &"light_strength", 0.65 * light_scale); _sp(2, &"light_strength", 0.70 * light_scale)
	_sp(5, &"light_strength", 0.90 * light_scale); _sp(6, &"light_strength", 0.95 * light_scale)


func clear_unit() -> void:
	_state = State.HIDDEN; _trail_mix.clear_points(); _trail_add.clear_points()
	for node in [_trail_mix, _trail_add, _body_pivot, _shadow_pivot, _deploy_beam, _glint_rect]: node.visible = false
	for i in [0, 3, 4]: _sp(i, &"dissolve", 1.0)
	for i in [3, 4]: _sp(i, &"charge_flash", 0.0)
	for i in [5, 6]: _sp(i, &"progress", 0.0)
	for i in [1, 2]: _sp(i, &"trail_fade", 0.0)


func sync_timeline(elapsed: float, _dt: float) -> void:
	if elapsed < _t[0] or elapsed >= DISSOLVE_END: clear_unit(); return
	var air: Vector2 = _pts[0]; var gy: float = _gy[0]; var ang: float = _alpha_fan
	var dis: float = 0.0; var fl: float = 0.0; var bp: float = -1.0; var gp: float = -1.0
	if elapsed < _t[0] + DEPLOY_DUR:
		_state = State.DEPLOYING
		var s: float = clampf((elapsed - _t[0]) / DEPLOY_DUR, 0.0, 1.0)
		dis = pow(1.0 - s, 3.0); bp = s; air = _pts[0] + Vector2(0.0, (1.0 - s) * -4.0)
	elif elapsed < _t[1]:
		_state = State.AIMING
		var s: float = clampf((elapsed - AIM_START) / maxf(0.01, WINDUP_END - AIM_START), 0.0, 1.0)
		ang = lerp_angle(_alpha_fan, _alpha_aim, s * s * (3.0 - 2.0 * s))
		air = _pts[0] + Vector2(0.0, sin(elapsed * 9.0 + _seed_offset) * 0.8)
	elif elapsed < _t[1] + PULLBACK_DUR:
		_state = State.PULLBACK
		var s: float = clampf((elapsed - _t[1]) / PULLBACK_DUR, 0.0, 1.0)
		air = _pts[0].lerp(_pts[1], 1.0 - pow(1.0 - s, 3.0)); ang = lerp_angle(_alpha_aim, _alpha_launch, s * s * (3.0 - 2.0 * s))
		fl = sin(s * PI); gp = s
	elif elapsed < _t[2]:
		_state = State.ATTACKING
		var s: float = clampf((elapsed - (_t[1] + PULLBACK_DUR)) / ATTACK_DUR, 0.0, 1.0)
		var u: float = pow(s, 1.55); air = _qbez(_pts[1], _pts[2], _pts[3], u); gy = lerpf(_gy[0], _gy[1], u)
		ang = _qbez_d(_pts[1], _pts[2], _pts[3], u).angle(); fl = maxf(0.0, 1.0 - s * 2.5) * 0.45
	elif elapsed < _t[3]:
		_state = State.BRAKING
		var bs: float = clampf((elapsed - _t[2]) / BRAKE_DUR, 0.0, 1.0); var v: float = 1.0 - pow(1.0 - bs, 3.0)
		air = _qbez(_pts[3], _pts[4], _pts[5], v); gy = lerpf(_gy[1], _gy[2], v)
		ang = lerp_angle(_qbez_d(_pts[3], _pts[4], _pts[5], v).angle(), -PI * 0.5, smoothstep(0.45, 1.0, bs))
	elif elapsed < _t[4] - RET_PREP_DUR:
		_state = State.HOVERING; gy = _gy[2]; ang = -PI * 0.5
		air = _pts[5] + Vector2(sin(elapsed * 28.0 + _seed_offset) * 0.5, sin(elapsed * 10.0 + _seed_offset * 1.3) * 1.4)
	elif elapsed < _t[4]:
		_state = State.RETURN_AIM
		gy = _gy[2]
		var ps: float = elapsed - (_t[4] - RET_PREP_DUR)
		var turn_k: float = smoothstep(0.0, RET_TURN_DUR, ps)
		var settle: float = 1.0 - turn_k
		air = _pts[5] + Vector2(sin(elapsed * 28.0 + _seed_offset) * (0.2 + 0.3 * settle), sin(elapsed * 10.0 + _seed_offset * 1.3) * (0.3 + 1.1 * settle))
		ang = lerp_angle(-PI * 0.5, _alpha_ret_aim, turn_k)
		if ps >= RET_TURN_DUR: fl = sin(clampf((ps - RET_TURN_DUR) / RET_HOLD_DUR, 0.0, 1.0) * PI) * 0.35
	elif elapsed < _t[5]:
		_state = State.RETURNING
		var s: float = clampf((elapsed - _t[4]) / RETURN_DUR, 0.0, 1.0); var w: float = s * s * (3.0 - 2.0 * s)
		air = _qbez(_pts[5], _pts[6], _pts[0], w); gy = lerpf(_gy[2], _gy[0], w)
		ang = lerp_angle(_alpha_ret_aim, _qbez_d(_pts[5], _pts[6], _pts[0], w).angle(), smoothstep(0.0, 0.22, s))
	else:
		_state = State.DOCKED
		var tau: float = elapsed - _t[5]
		var bounce: Vector2 = _pts[7] * (5.0 * exp(-18.0 * tau) * sin(26.0 * tau)) if tau < 0.14 else Vector2.ZERO
		air = _pts[0] + bounce + Vector2(0.0, sin(elapsed * 7.0 + _seed_offset) * 0.8)
		ang = lerp_angle(_pts[7].angle(), _alpha_fan, clampf(tau / 0.18, 0.0, 1.0))
		if tau < 0.16: gp = tau / 0.16; fl = sin(gp * PI) * 0.70
	if elapsed >= DISSOLVE_START:
		dis = clampf((elapsed - DISSOLVE_START) / (DISSOLVE_END - DISSOLVE_START), 0.0, 1.0)
	_apply_frame(elapsed, air, gy, ang, dis, fl, bp, gp)


func _apply_frame(el: float, air: Vector2, gy: float, ang: float, dis: float, fl: float, bp: float, gp: float) -> void:
	_body_pivot.visible = true; _body_pivot.position = air.round(); _body_pivot.rotation = ang
	_shadow_pivot.visible = true; _shadow_pivot.position = Vector2(roundf(air.x), roundf(gy))
	_shadow_pivot.scale = VfxSpace.ground_scale(clampf(1.0 - maxf(0.0, gy - air.y) / 140.0, 0.40, 1.05))
	for i in [0, 3, 4]: _sp(i, &"anim_time", el); _sp(i, &"dissolve", dis)
	for i in [3, 4]: _sp(i, &"charge_flash", fl)
	_deploy_beam.visible = bp >= 0.0
	if _deploy_beam.visible:
		_deploy_beam.position = Vector2(roundf(_pts[0].x) - 5.0, roundf(_pts[0].y) - 26.0)
		_sp(5, &"anim_time", el); _sp(5, &"progress", clampf(bp, 0.0, 1.0))
	_glint_rect.visible = gp >= 0.0
	if _glint_rect.visible:
		var tip: Vector2 = _body_pivot.position + Vector2.RIGHT.rotated(ang) * TIP_OFFSET
		_glint_rect.position = Vector2(roundf(tip.x) - 11.0, roundf(tip.y) - 11.0)
		_sp(6, &"anim_time", el); _sp(6, &"progress", clampf(gp, 0.0, 1.0))
	_update_trail(el)


func _update_trail(el: float) -> void:
	var t_atk: float = _t[1] + PULLBACK_DUR
	var ts: float = 0.0; var te: float = 0.0; var fade: float = 0.0
	if el > t_atk and el < _t[3] + TRAIL_LIFE:
		ts = maxf(t_atk, el - TRAIL_LIFE); te = minf(_t[3], el)
		fade = 1.0 if el <= _t[3] else clampf(1.0 - (el - _t[3]) / TRAIL_LIFE, 0.0, 1.0)
	elif el > _t[4] and el < _t[5] + TRAIL_LIFE:
		ts = maxf(_t[4], el - TRAIL_LIFE); te = minf(_t[5], el)
		fade = 1.0 if el <= _t[5] else clampf(1.0 - (el - _t[5]) / TRAIL_LIFE, 0.0, 1.0)
	var show: bool = te - ts >= 0.012 and fade > 0.01
	_trail_mix.visible = show; _trail_add.visible = show
	if not show:
		_trail_mix.clear_points(); _trail_add.clear_points()
		return
	var curve: PackedVector2Array = PackedVector2Array()
	for i in range(TRAIL_SAMPLES):
		curve.append(_sample_flight(lerpf(ts, te, float(i) / float(TRAIL_SAMPLES - 1))))
	_trail_mix.points = curve; _trail_add.points = curve
	for i in [1, 2]: _sp(i, &"anim_time", el); _sp(i, &"trail_fade", fade)


func _sample_flight(tau: float) -> Vector2:
	if tau < _t[2]:
		return _qbez(_pts[1], _pts[2], _pts[3], pow(clampf((tau - (_t[1] + PULLBACK_DUR)) / ATTACK_DUR, 0.0, 1.0), 1.55))
	if tau <= _t[3]:
		return _qbez(_pts[3], _pts[4], _pts[5], 1.0 - pow(1.0 - clampf((tau - _t[2]) / BRAKE_DUR, 0.0, 1.0), 3.0))
	var s: float = clampf((tau - _t[4]) / RETURN_DUR, 0.0, 1.0)
	return _qbez(_pts[5], _pts[6], _pts[0], s * s * (3.0 - 2.0 * s))


func _sp(idx: int, key: StringName, val: float) -> void:
	if idx < _mats.size() and _mats[idx] != null: _mats[idx].set_shader_parameter(key, val)


static func _qbez(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var it: float = 1.0 - t
	return p0 * (it * it) + p1 * (2.0 * it * t) + p2 * (t * t)


static func _qbez_d(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var d: Vector2 = (p1 - p0) * (2.0 * (1.0 - t)) + (p2 - p1) * (2.0 * t)
	return d.normalized() if d.length_squared() > 0.0001 else Vector2.RIGHT
