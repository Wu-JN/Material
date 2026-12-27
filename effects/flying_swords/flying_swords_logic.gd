class_name FlyingSwordsLogic
extends Node2D

## 六柄灵剑齐射主世界逻辑与池化生命周期控制器（碰撞 / 打击锚点 / 光源 / 全屏后处理）
## 视觉层（FlyingSwordsVisual）置于 PixelVFXLayer 离屏 SubViewport，通过脚本单向同步。

signal pool_finished(node: Node)
signal atmosphere_darken_requested(target_color: Color, duration: float)
signal camera_zoom_requested(zoom_scale: float, duration: float)
signal camera_shake_requested(intensity: float, duration: float)
signal hitstop_requested(duration: float, time_scale: float)
signal hit_cue_requested(cue: VFXHitCue)
signal reset_environment_requested()
signal sword_hit(hit_index: int, hit_pos: Vector2, hit_targets: Array[Node], cue: VFXHitCue)

const ATMOSPHERE_DARK_COLOR: Color = Color(0.86, 0.87, 0.92, 1.0)
const ATMOSPHERE_RESTORE_TIME: float = 2.86
const DEFAULT_TRAVEL_DIST: float = 180.0
const HIT_HEIGHT_OFFSET: float = -24.0
const HIT_RADIUS_NORMAL: float = 38.0
const HIT_RADIUS_FINISHER: float = 56.0
const FINISHER_HIT_INDEX: int = 5
const DEFAULT_TIMING_FALLBACK_SPAN: float = 3.55

@export var timing: VFXTiming = preload("./flying_swords_timing.tres")
@export var default_palette: VfxPalette = preload("./flying_swords_palette.tres")
@export var auto_launch: bool = false

@onready var hit_area: Area2D = $HitArea
@onready var caster_aura_light: PointLight2D = $CasterAuraLight
@onready var impact_light: PointLight2D = $ImpactLight
@onready var screen_fx: ScreenVFXLayer = $ScreenVFXLayer

var _visual: Node = null
var _caster: Node = null
var _caster_pos: Vector2 = VfxSpace.DEFAULT_CASTER_POS
var _target_ground: Vector2 = VfxSpace.DEFAULT_TARGET_POS
var _active_palette: VfxPalette = null
var _seed: int = 1
var _light_scale: float = 1.0
var _flip: bool = false
var _speed_scale: float = 1.0
var _elapsed: float = 0.0
var _hits_dispatched: int = 0
var _impact_energy: float = 0.0
var _atmosphere_restored: bool = false
var _active: bool = false
var _finishing: bool = false
var _recycling: bool = false


func _ready() -> void:
	_active_palette = default_palette
	caster_aura_light.scale = VfxSpace.GROUND_SCALE
	impact_light.scale = VfxSpace.GROUND_SCALE
	if auto_launch and not get_meta(&"_pool_managed", false): activate_from_pool({})


func _exit_tree() -> void:
	if is_instance_valid(screen_fx): screen_fx.reset_immediate()


func _process(delta: float) -> void:
	if not _active or _recycling: return
	var dt: float = maxf(0.0, delta * _speed_scale)
	var prev_t: float = _elapsed
	_elapsed += dt
	if is_instance_valid(_visual) and _visual.has_method(&"sync_timeline"):
		_visual.call(&"sync_timeline", _elapsed, dt)
	_update_lights(dt)
	_dispatch_due_hits(prev_t, _elapsed)
	if not _atmosphere_restored and _elapsed >= ATMOSPHERE_RESTORE_TIME:
		_atmosphere_restored = true
		atmosphere_darken_requested.emit(Color.WHITE, 0.35)
	var total_span: float = timing.get_total_span() if timing != null else DEFAULT_TIMING_FALLBACK_SPAN
	if _elapsed >= total_span: _finish_and_recycle()


## 对象池出池激活：定位逻辑节点与光源、配置视觉层并启动齐射时间轴
func activate_from_pool(data: Dictionary) -> void:
	_recycling = false
	_finishing = false
	_active = true
	_atmosphere_restored = false
	_elapsed = 0.0
	_hits_dispatched = 0
	_impact_energy = 0.0
	_visual = data["visual"] as Node if data.has("visual") else null
	_caster = data["caster"] as Node if data.has("caster") else null
	var fallback_origin: Vector2 = (data["position"] as Vector2) if data.has("position") else VfxSpace.DEFAULT_CASTER_POS
	_caster_pos = (data["caster_pos"] as Vector2) if data.has("caster_pos") else fallback_origin
	var raw_dir: Vector2 = (data["direction"] as Vector2) if data.has("direction") else Vector2.RIGHT
	var dir: Vector2 = raw_dir.normalized() if raw_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var fallback_target: Vector2 = VfxSpace.clamp_to_arena(_caster_pos + dir * DEFAULT_TRAVEL_DIST)
	_target_ground = VfxSpace.clamp_to_arena((data["target_pos"] as Vector2) if data.has("target_pos") else fallback_target)
	var raw_pal: Variant = data["palette"] if data.has("palette") else null
	var pal: VfxPalette = (raw_pal as VfxPalette) if raw_pal is VfxPalette else default_palette
	_seed = VFXSeed.resolve_seed(data, 1)
	_light_scale = maxf(0.0, float(data["light_scale"])) if data.has("light_scale") else 1.0
	_flip = bool(data["flip"]) if data.has("flip") else false
	_speed_scale = maxf(0.0, float(data["speed_scale"])) if data.has("speed_scale") else 1.0
	global_position = _target_ground
	hit_area.position = Vector2.ZERO
	hit_area.set_deferred(&"monitoring", true)
	impact_light.position = Vector2.ZERO
	impact_light.scale = VfxSpace.GROUND_SCALE
	caster_aura_light.global_position = _caster_pos
	caster_aura_light.scale = VfxSpace.GROUND_SCALE
	if is_instance_valid(screen_fx): screen_fx.reset_immediate()
	apply_palette(pal)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(_visual):
		if _visual is Node2D: (_visual as Node2D).global_position = Vector2.ZERO
		if _visual.has_method(&"activate_from_pool"):
			_visual.call(&"activate_from_pool", {
				"caster_pos": _caster_pos, "target_pos": _target_ground, "palette": _active_palette,
				"seed": _seed, "light_scale": _light_scale, "flip": _flip, "speed_scale": _speed_scale,
			})
	_update_lights(0.0)
	atmosphere_darken_requested.emit(ATMOSPHERE_DARK_COLOR, 0.35)


## 供宿主在首次绑定导演信号后补发初始环境压暗请求
func sync_initial_stage_requests() -> void:
	if _active and not _atmosphere_restored and not _recycling:
		atmosphere_darken_requested.emit(ATMOSPHERE_DARK_COLOR, 0.35)


## 外部中断并立即回收逻辑与配对视觉节点
func interrupt_and_recycle() -> void:
	if _recycling: return
	_recycling = true
	_finishing = true
	_active = false
	_disable_local_fx()
	var vis: Node = _visual
	_visual = null
	if is_instance_valid(vis):
		if vis.has_method(&"deactivate_to_pool"): vis.call(&"deactivate_to_pool")
		VFXPool.recycle(vis)
	reset_environment_requested.emit()
	pool_finished.emit(self)


## 对象池入池休眠清理（不重复触发 recycle）
func deactivate_to_pool() -> void:
	_active = false
	_finishing = false
	_disable_local_fx()
	_visual = null
	_caster = null


## 注入调色板至主世界光源并同步配对视觉层（传 null 复原默认色板）
func apply_palette(palette: VfxPalette) -> void:
	_active_palette = palette if palette != null else default_palette
	if _active_palette != null:
		_active_palette.apply_to_light(caster_aura_light, _light_scale * _compute_aura_factor())
		_active_palette.apply_to_light(impact_light, _light_scale * _impact_energy)
	if is_instance_valid(_visual) and _visual.has_method(&"apply_palette"):
		_visual.call(&"apply_palette", _active_palette)


func get_active_palette() -> VfxPalette: return _active_palette
func get_timing() -> VFXTiming: return timing
func set_vfx_speed(new_speed: float) -> void:
	_speed_scale = maxf(0.0, new_speed)
	if is_instance_valid(_visual) and _visual.has_method(&"set_vfx_speed"): _visual.call(&"set_vfx_speed", _speed_scale)


func _dispatch_due_hits(prev_t: float, curr_t: float) -> void:
	if timing == null: return
	var hit_air_pos: Vector2 = _target_ground + Vector2(0.0, HIT_HEIGHT_OFFSET)
	for cue: VFXHitCue in timing.get_hits_in_window(prev_t, curr_t):
		var hit_idx: int = _hits_dispatched
		var is_finisher: bool = (cue.tag == &"sword_hit_finisher" or hit_idx >= FINISHER_HIT_INDEX)
		var hit_targets: Array[Node] = _collect_targets(HIT_RADIUS_FINISHER if is_finisher else HIT_RADIUS_NORMAL)
		hit_cue_requested.emit(cue)
		if cue.shake_intensity > 0.0 and cue.shake_duration > 0.0:
			camera_shake_requested.emit(cue.shake_intensity, cue.shake_duration)
		if cue.freeze_duration > 0.0:
			hitstop_requested.emit(cue.freeze_duration, cue.freeze_time_scale)
		sword_hit.emit(hit_idx, hit_air_pos, hit_targets, cue)
		if is_instance_valid(_visual) and _visual.has_method(&"trigger_hit_impact"):
			_visual.call(&"trigger_hit_impact", hit_idx, hit_air_pos, _target_ground, is_finisher)
		_impact_energy = 2.6 if is_finisher else 1.35
		impact_light.enabled = true
		if _active_palette != null:
			_active_palette.apply_to_light(impact_light, _light_scale * _impact_energy)
		if is_finisher and is_instance_valid(screen_fx):
			var flash_col: Color = _active_palette.light_color.lerp(Color.WHITE, 0.55) if _active_palette != null else Color.WHITE
			screen_fx.trigger_white_flash(0.18, 0.08, flash_col)
			screen_fx.trigger_shockwave(hit_air_pos, 0.28, 0.72, 0.018)
		_hits_dispatched += 1


func _collect_targets(radius: float) -> Array[Node]:
	var targets: Array[Node] = []
	if not is_instance_valid(hit_area): return targets
	for area: Area2D in hit_area.get_overlapping_areas():
		if not is_instance_valid(area): continue
		if is_instance_valid(_caster) and (area == _caster or _caster.is_ancestor_of(area)): continue
		if VfxSpace.is_point_in_ground_ellipse(area.global_position, _target_ground, radius):
			targets.append(area)
	return targets


func _update_lights(dt: float) -> void:
	caster_aura_light.global_position = _caster_pos
	caster_aura_light.scale = VfxSpace.GROUND_SCALE
	var aura_k: float = _compute_aura_factor()
	caster_aura_light.enabled = aura_k > 0.01
	if caster_aura_light.enabled and _active_palette != null:
		_active_palette.apply_to_light(caster_aura_light, _light_scale * aura_k)
	impact_light.scale = VfxSpace.GROUND_SCALE
	if _impact_energy > 0.0: _impact_energy = maxf(0.0, _impact_energy - dt * 6.5)
	impact_light.enabled = _impact_energy > 0.01
	if impact_light.enabled and _active_palette != null:
		_active_palette.apply_to_light(impact_light, _light_scale * _impact_energy)


func _compute_aura_factor() -> float:
	if _elapsed <= 0.55: return clampf(_elapsed / 0.55, 0.0, 1.0)
	if _elapsed <= 1.61: return lerpf(0.95, 0.50, (_elapsed - 0.55) / 1.06)
	if _elapsed <= 2.90: return lerpf(0.50, 0.0, (_elapsed - 1.61) / 1.29)
	return 0.0


func _disable_local_fx() -> void:
	_impact_energy = 0.0
	if is_instance_valid(hit_area):
		hit_area.monitoring = false
		hit_area.set_deferred(&"monitoring", false)
	if is_instance_valid(caster_aura_light): caster_aura_light.enabled = false
	if is_instance_valid(impact_light): impact_light.enabled = false
	if is_instance_valid(screen_fx): screen_fx.reset_immediate()


func _finish_and_recycle() -> void:
	if _finishing or _recycling: return
	_finishing = true
	_recycling = true
	_active = false
	_disable_local_fx()
	var vis: Node = _visual
	_visual = null
	if is_instance_valid(vis): VFXPool.recycle(vis)
	reset_environment_requested.emit()
	pool_finished.emit(self)
