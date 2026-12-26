class_name ExplosionVisual
extends Node2D

## 惠惠爆裂魔法离屏纯视觉总控（挂载于 PixelVFXLayer.VFXRoot）
## 无碰撞体与光源，负责 5 层 2.5D 魔法阵、通天火柱、翻滚穹顶、弹坑余温与 4 组像素粒子。
signal pool_finished(node: Node)

@onready var crater_decal: ColorRect = $CraterPivot/CraterDecal
@onready var ground_circle_outer: ColorRect = $GroundMagicPivot/GroundCircleOuter
@onready var ground_circle_mid: ColorRect = $GroundMagicPivot/GroundCircleMid
@onready var ground_circle_inner: ColorRect = $GroundMagicPivot/GroundCircleInner
@onready var ground_shockwave: ColorRect = $GroundWavePivot/GroundShockwave
@onready var sky_circle_lower: ColorRect = $SkyMagicLowerPivot/SkyCircleLower
@onready var sky_circle_upper: ColorRect = $SkyMagicUpperPivot/SkyCircleUpper
@onready var fire_pillar: ColorRect = $BlastBody/FirePillar
@onready var fire_dome: ColorRect = $BlastBody/FireDome
@onready var singularity_core: ColorRect = $SingularityCore
@onready var rising_embers: GPUParticles2D = $Particles/RisingEmbers
@onready var suction_embers: GPUParticles2D = $Particles/SuctionEmbers
@onready var burst_sparks: GPUParticles2D = $Particles/BurstSparks
@onready var falling_ash: GPUParticles2D = $Particles/FallingAsh

var _circle_rects: Array[ColorRect] = []
var _circle_mats: Array[ShaderMaterial] = []
var _circle_speeds: Array[float] = [0.65, -1.05, 1.45, -1.25, 1.85]
var _shockwave_mat: ShaderMaterial = null
var _pillar_mat: ShaderMaterial = null
var _dome_mat: ShaderMaterial = null
var _crater_mat: ShaderMaterial = null
var _singularity_mat: ShaderMaterial = null
var _active_tweens: Array[Tween] = []
var _anim_time: float = 0.0
var _spin_multiplier: float = 1.0
var _circles_spinning: bool = false
var _ash_emit_timer: float = 0.0
var _ash_emitting_countdown: bool = false
var _singularity_jitter: bool = false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_circle_rects = [ground_circle_outer, ground_circle_mid, ground_circle_inner, sky_circle_lower, sky_circle_upper]
	for rect: ColorRect in _circle_rects:
		rect.pivot_offset = rect.size * 0.5
		_circle_mats.append(_dup_shader_mat(rect))
	for rect: ColorRect in [ground_shockwave, crater_decal, singularity_core]:
		rect.pivot_offset = rect.size * 0.5
	_shockwave_mat = _dup_shader_mat(ground_shockwave)
	_pillar_mat = _dup_shader_mat(fire_pillar)
	_dome_mat = _dup_shader_mat(fire_dome)
	_crater_mat = _dup_shader_mat(crater_decal)
	_singularity_mat = _dup_shader_mat(singularity_core)
	_reset_visual_state()

func _exit_tree() -> void:
	_kill_all_tweens()

func _process(delta: float) -> void:
	_anim_time += delta
	if _circles_spinning:
		for i: int in range(_circle_rects.size()):
			if _circle_rects[i].visible: _circle_rects[i].rotation += _circle_speeds[i] * _spin_multiplier * delta
			_set_mat_float(_anim_time, _circle_mats[i], &"anim_time")
	if singularity_core.visible:
		_set_mat_float(_anim_time, _singularity_mat, &"anim_time")
		if _singularity_jitter:
			var j: float = 0.85 + 0.30 * absf(sin(_anim_time * 42.0))
			singularity_core.scale = Vector2(j, j)
	if fire_pillar.visible: _set_mat_float(_anim_time, _pillar_mat, &"anim_time")
	if fire_dome.visible: _set_mat_float(_anim_time, _dome_mat, &"anim_time")
	if _ash_emitting_countdown:
		_ash_emit_timer -= delta
		if _ash_emit_timer <= 0.0:
			_ash_emitting_countdown = false
			falling_ash.emitting = false

## 严格 4 步防拉丝出池激活协议
func activate_from_pool(data: Dictionary) -> void:
	_kill_all_tweens()
	if data.has("position"): global_position = data["position"] as Vector2
	rotation = 0.0
	scale = Vector2.ONE
	_reset_visual_state()
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	rising_embers.restart()
	rising_embers.emitting = true

func deactivate_to_pool() -> void:
	_kill_all_tweens()
	_reset_visual_state()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

## 阶段 1：地面 3 层 + 高空 2 层魔法阵错峰展开并正反旋转
func begin_chanting() -> void:
	_circles_spinning = true
	_spin_multiplier = 1.0
	var delays: Array[float] = [0.0, 0.18, 0.36, 0.50, 0.78]
	var durations: Array[float] = [0.55, 0.50, 0.45, 0.48, 0.44]
	for i: int in range(_circle_rects.size()):
		var rect: ColorRect = _circle_rects[i]
		rect.visible = true
		rect.scale = Vector2(0.15, 0.15)
		var tw: Tween = _make_tween()
		tw.tween_interval(delays[i])
		tw.tween_property(rect, "scale", Vector2.ONE, durations[i]).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if _circle_mats[i] != null:
			var mtw: Tween = _make_tween()
			mtw.tween_interval(delays[i])
			mtw.tween_method(_set_mat_float.bind(_circle_mats[i], &"unfurl_progress"), 0.0, 1.0, durations[i])

## 阶段 2a：加速旋转、向中心坍缩、切换向心抽吸粒子并点亮奇点
func begin_collapse(duration: float) -> void:
	var d: float = maxf(duration, 0.05)
	rising_embers.emitting = false
	suction_embers.visible = true
	suction_embers.restart()
	suction_embers.emitting = true
	_make_tween().tween_property(self, "_spin_multiplier", 4.8, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	for i: int in range(_circle_rects.size()):
		_make_tween().tween_property(_circle_rects[i], "scale", Vector2(0.06, 0.06), d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if _circle_mats[i] != null:
			_make_tween().tween_method(_set_mat_float.bind(_circle_mats[i], &"collapse_progress"), 0.0, 1.0, d)
	singularity_core.visible = true
	singularity_core.scale = Vector2(0.2, 0.2)
	_singularity_jitter = false
	_make_tween().tween_property(singularity_core, "scale", Vector2.ONE, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 阶段 2b：死寂停顿，全场仅余极小超亮纯白奇点高频微颤
func begin_silence() -> void:
	_circles_spinning = false
	suction_embers.emitting = false
	suction_embers.visible = false
	for rect: ColorRect in _circle_rects: rect.visible = false
	singularity_core.visible = true
	singularity_core.scale = Vector2(0.85, 0.85)
	_singularity_jitter = true

## 阶段 2c：黑白冲击帧期间放大奇点核以增强二值化对比
func begin_impact_core() -> void:
	_singularity_jitter = false
	singularity_core.visible = true
	singularity_core.scale = Vector2(1.9, 1.9)

## 阶段 3：地面椭圆冲击波气浪 + 通天火柱 + 顶部翻滚穹顶 + 爆发碎屑
func begin_detonation() -> void:
	singularity_core.visible = false
	_singularity_jitter = false
	ground_shockwave.visible = true
	ground_shockwave.scale = Vector2(0.18, 0.18)
	_make_tween().tween_property(ground_shockwave, "scale", Vector2(1.25, 1.25), 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _shockwave_mat != null:
		var swm: Tween = _make_tween()
		swm.tween_method(_set_mat_float.bind(_shockwave_mat, &"ring_radius"), 0.12, 0.96, 0.48)
		swm.parallel().tween_method(_set_mat_float.bind(_shockwave_mat, &"dissolve_progress"), 0.0, 1.0, 0.50).set_delay(0.10)
		swm.tween_callback(ground_shockwave.hide)
	fire_pillar.visible = true
	fire_pillar.scale = Vector2(0.55, 1.0)
	_make_tween().tween_property(fire_pillar, "scale", Vector2(1.08, 1.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _pillar_mat != null: _make_tween().tween_method(_set_mat_float.bind(_pillar_mat, &"rise_progress"), 0.08, 1.0, 0.14)
	fire_dome.visible = true
	fire_dome.scale = Vector2(0.22, 0.22)
	var dtw: Tween = _make_tween()
	dtw.tween_interval(0.05)
	dtw.tween_property(fire_dome, "scale", Vector2(1.12, 1.06), 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _dome_mat != null:
		var dm: Tween = _make_tween()
		dm.tween_interval(0.05)
		dm.tween_method(_set_mat_float.bind(_dome_mat, &"expand_progress"), 0.15, 1.0, 0.28)
	burst_sparks.visible = true
	burst_sparks.restart()
	burst_sparks.emitting = true

## 阶段 4：向上噪声溶解消散 + 焦黑弹坑余温冷却 + 漫天灰烬飘落
func begin_dissolve(duration: float) -> void:
	var dt: float = clampf(duration * 0.72, 0.8, 1.35)
	if _pillar_mat != null:
		var pm: Tween = _make_tween()
		pm.tween_method(_set_mat_float.bind(_pillar_mat, &"dissolve_progress"), 0.0, 1.0, dt)
		pm.tween_callback(fire_pillar.hide)
	if _dome_mat != null:
		var dm: Tween = _make_tween()
		dm.tween_method(_set_mat_float.bind(_dome_mat, &"dissolve_progress"), 0.0, 1.0, dt + 0.08)
		dm.tween_callback(fire_dome.hide)
	crater_decal.visible = true
	if _crater_mat != null:
		_apply_params(_crater_mat, {"ember_heat": 1.0, "decal_alpha": 1.0})
		var cm: Tween = _make_tween()
		cm.tween_method(_set_mat_float.bind(_crater_mat, &"ember_heat"), 1.0, 0.0, dt * 0.88)
		cm.tween_method(_set_mat_float.bind(_crater_mat, &"decal_alpha"), 1.0, 0.0, maxf(duration - dt * 0.88 - 0.12, 0.35))
		cm.tween_callback(crater_decal.hide)
	falling_ash.visible = true
	falling_ash.restart()
	falling_ash.emitting = true
	_ash_emit_timer = clampf(duration * 0.42, 0.4, 0.85)
	_ash_emitting_countdown = true

func _reset_visual_state() -> void:
	_anim_time = 0.0
	_spin_multiplier = 1.0
	_circles_spinning = false
	_ash_emitting_countdown = false
	_ash_emit_timer = 0.0
	_singularity_jitter = false
	for i: int in range(_circle_rects.size()):
		_circle_rects[i].visible = false
		_circle_rects[i].rotation = 0.0
		_circle_rects[i].scale = Vector2.ONE
		_apply_params(_circle_mats[i], {"anim_time": 0.0, "unfurl_progress": 0.0, "collapse_progress": 0.0, "dissolve_progress": 0.0})
	for rect: ColorRect in [ground_shockwave, fire_pillar, fire_dome, crater_decal, singularity_core]:
		rect.visible = false
		rect.scale = Vector2.ONE
	_apply_params(_shockwave_mat, {"ring_radius": 0.12, "dissolve_progress": 0.0})
	_apply_params(_pillar_mat, {"anim_time": 0.0, "rise_progress": 0.0, "dissolve_progress": 0.0})
	_apply_params(_dome_mat, {"anim_time": 0.0, "expand_progress": 0.0, "dissolve_progress": 0.0})
	_apply_params(_crater_mat, {"ember_heat": 1.0, "decal_alpha": 1.0})
	for p: GPUParticles2D in [rising_embers, suction_embers, burst_sparks, falling_ash]:
		p.emitting = false
	suction_embers.visible = true

func _dup_shader_mat(rect: ColorRect) -> ShaderMaterial:
	if rect.material is ShaderMaterial:
		var m: ShaderMaterial = rect.material.duplicate() as ShaderMaterial
		rect.material = m
		return m
	return null

func _make_tween() -> Tween:
	var tw: Tween = create_tween()
	_active_tweens.append(tw)
	return tw

func _kill_all_tweens() -> void:
	for tw: Tween in _active_tweens:
		if tw != null and tw.is_valid(): tw.kill()
	_active_tweens.clear()

func _set_mat_float(value: float, mat: ShaderMaterial, param_name: StringName) -> void:
	if mat != null: mat.set_shader_parameter(param_name, value)

func _apply_params(mat: ShaderMaterial, params: Dictionary) -> void:
	if mat == null: return
	for key: String in params.keys():
		mat.set_shader_parameter(StringName(key), params[key])
