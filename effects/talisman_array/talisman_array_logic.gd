class_name TalismanArrayLogic
extends Node2D

## 道符阵列主世界逻辑：2.5D 椭圆伤害区域、四段式时序、PointLight2D 与 ScreenVFXLayer。
## 与离屏 PixelVFXLayer 的 TalismanArrayVisual 分离，通过数据协议同步。

signal pool_finished(node: Node)
signal phase_changed(phase: int)
signal targets_hit(targets: Array[Node], cue: VFXHitCue)
signal atmosphere_darken_requested(target_color: Color, duration: float)
signal camera_zoom_requested(zoom_scale: float, duration: float)
signal camera_shake_requested(intensity: float, duration: float)
signal hitstop_requested(duration: float, time_scale: float)
signal hit_cue_requested(cue: VFXHitCue)
signal reset_environment_requested()

enum Phase { IDLE = 0, UNFOLD = 1, RAIN = 2, DETONATE = 3, DISSOLVE = 4 }

const FALLBACK_TIMING: VFXTiming = preload("./talisman_array_timing.tres")
const FALLBACK_PALETTE: VfxPalette = preload("./talisman_array_palette.tres")
const FALLBACK_VISUAL_SCENE: PackedScene = preload("./talisman_array_visual.tscn")

const TIME_UNFOLD_END: float = 0.60
const TIME_MASTER_DROP: float = 2.36
const TIME_DETONATE_PHASE: float = 2.40
const TIME_MASTER_SLAM: float = 2.46
const TIME_DETONATE_BURST: float = 2.52
const TIME_FLASH_HOLD_END: float = 2.60
const TIME_DISSOLVE_START: float = 2.84
const TIME_LIGHT_FADE_END: float = 3.42
const DEFAULT_TOTAL_SPAN: float = 3.55
const DEFAULT_SEED: int = 101
const DARKEN_BRIGHTNESS: float = 0.56
const FLASH_COLOR_DEFAULT: Color = Color(1.0, 0.96, 0.84, 1.0)
const FLASH_COLOR_COOL: Color = Color(0.84, 0.96, 1.0, 1.0)

@export var timing: VFXTiming = null
@export var default_palette: VfxPalette = null
@export var visual_scene: PackedScene = null
@export var auto_launch: bool = false
@export var recycle_tail_margin: float = 0.10

@onready var damage_area: Area2D = $DamageArea
@onready var damage_shape: CollisionShape2D = $DamageArea/CollisionShape2D
@onready var formation_light: PointLight2D = $FormationLight
@onready var detonate_light: PointLight2D = $DetonateLight
@onready var screen_vfx: ScreenVFXLayer = $ScreenVFXLayer

var _active: bool = false
var _recycled: bool = false
var _elapsed: float = 0.0
var _prev_elapsed: float = -0.001
var _phase: int = Phase.IDLE
var _speed_scale: float = 1.0
var _light_scale: float = 1.0
var _seed: int = DEFAULT_SEED
var _take: int = 0
var _flip: bool = false
var _caster: Node = null
var _active_palette: VfxPalette = null
var _visual: Node = null
var _owns_visual: bool = false
var _atmosphere_darkened: bool = false
var _fired_events: Dictionary = {}


func _ready() -> void:
	if timing == null: timing = FALLBACK_TIMING
	if default_palette == null: default_palette = FALLBACK_PALETTE
	if visual_scene == null: visual_scene = FALLBACK_VISUAL_SCENE
	if damage_shape != null and damage_shape.shape != null and not damage_shape.shape.resource_local_to_scene:
		damage_shape.shape = damage_shape.shape.duplicate() as Shape2D
	if damage_shape != null and damage_shape.shape is CapsuleShape2D:
		var cap: CapsuleShape2D = damage_shape.shape as CapsuleShape2D
		cap.radius = (cap.height * 0.5) * VfxSpace.GROUND_Y_SCALE
	if is_instance_valid(formation_light):
		formation_light.scale = VfxSpace.GROUND_SCALE
	if is_instance_valid(screen_vfx):
		screen_vfx.layer = VfxSpace.SCREEN_VFX_CANVAS_LAYER
	_active_palette = default_palette
	_apply_light_palette()
	if auto_launch and not get_meta(&"_pool_managed", false):
		activate_from_pool({"position": global_position, "seed": DEFAULT_SEED})


func _exit_tree() -> void:
	_set_lights_state(false, 0.0)
	if is_instance_valid(screen_vfx): screen_vfx.reset_immediate()
	if _owns_visual and is_instance_valid(_visual):
		_visual.queue_free()
		_visual = null
		_owns_visual = false


func _process(delta: float) -> void:
	if not _active or _recycled: return
	var dt: float = delta * _speed_scale
	if dt <= 0.0:
		_sync_visual()
		return
	_prev_elapsed = _elapsed
	_elapsed += dt
	_update_stage_transitions()
	_process_hit_cues()
	_update_lights()
	_sync_visual()
	var total_span: float = timing.get_total_span() if timing != null else DEFAULT_TOTAL_SPAN
	if _elapsed >= total_span + recycle_tail_margin and _is_visual_finished():
		_finish_and_recycle()


## 对象池出池激活入口
func activate_from_pool(data: Dictionary) -> void:
	if data.has("position"): global_position = data["position"] as Vector2
	rotation = 0.0
	scale = Vector2.ONE
	_seed = VFXSeed.resolve_seed(data, DEFAULT_SEED)
	_take = int(data["take"]) if data.has("take") else 0
	_light_scale = maxf(0.0, float(data["light_scale"])) if data.has("light_scale") else 1.0
	_speed_scale = maxf(0.0, float(data["speed_scale"])) if data.has("speed_scale") else 1.0
	_flip = bool(data["flip"]) if data.has("flip") else false
	_caster = data["caster"] as Node if data.has("caster") and data["caster"] is Node else null
	_bind_visual_from_data(data)
	apply_palette(_resolve_palette(data))
	if is_instance_valid(_visual) and _visual.has_method(&"activate_from_pool"):
		_visual.call(&"activate_from_pool", {
			"position": global_position, "seed": _seed, "take": _take,
			"palette": _active_palette, "light_scale": _light_scale,
			"flip": _flip, "speed_scale": _speed_scale,
		})
	_elapsed = 0.0
	_prev_elapsed = -0.001
	_phase = Phase.UNFOLD
	_fired_events.clear()
	_recycled = false
	_active = true
	_atmosphere_darkened = true
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(damage_area): damage_area.set_deferred(&"monitoring", true)
	_set_lights_state(true, 0.0)
	if is_instance_valid(screen_vfx): screen_vfx.reset_immediate()
	phase_changed.emit(Phase.UNFOLD)
	atmosphere_darken_requested.emit(_compute_darken_color(DARKEN_BRIGHTNESS), 0.35)
	_sync_visual()


## 动态切换调色板（传 null 安全恢复默认道符配色）
func apply_palette(palette: VfxPalette) -> void:
	_active_palette = palette if palette != null else default_palette
	_apply_light_palette()
	if _active and _atmosphere_darkened:
		atmosphere_darken_requested.emit(_compute_darken_color(DARKEN_BRIGHTNESS), 0.20)
	if is_instance_valid(_visual) and _visual.has_method(&"apply_palette"):
		_visual.call(&"apply_palette", _active_palette)


## 中途打断并立即清理回收（零残留、复位舞台环境）
func interrupt_and_recycle() -> void:
	if _recycled: return
	_recycled = true
	_active = false
	_atmosphere_darkened = false
	reset_environment_requested.emit()
	if is_instance_valid(screen_vfx): screen_vfx.reset_immediate()
	_release_visual()
	deactivate_to_pool()
	if not get_meta(&"_in_pool", false): pool_finished.emit(self)


## 对象池入池休眠清理（幂等）
func deactivate_to_pool() -> void:
	_active = false
	_phase = Phase.IDLE
	_atmosphere_darkened = false
	_fired_events.clear()
	_caster = null
	if is_instance_valid(damage_area): damage_area.set_deferred(&"monitoring", false)
	_set_lights_state(false, 0.0)
	if is_instance_valid(screen_vfx): screen_vfx.reset_immediate()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func get_active_visual() -> Node:
	return _visual if is_instance_valid(_visual) else null


func get_current_phase() -> int:
	return _phase


func get_elapsed_time() -> float:
	return _elapsed


func _bind_visual_from_data(data: Dictionary) -> void:
	if data.has("visual") and data["visual"] is Node and is_instance_valid(data["visual"] as Node):
		var incoming: Node = data["visual"] as Node
		if _owns_visual and is_instance_valid(_visual) and _visual != incoming: _visual.queue_free()
		_visual = incoming
		_owns_visual = false
		return
	if not is_instance_valid(_visual) and visual_scene != null and not get_meta(&"_pool_managed", false):
		var standalone: Node = visual_scene.instantiate()
		add_child(standalone)
		_visual = standalone
		_owns_visual = true


func _resolve_palette(data: Dictionary) -> VfxPalette:
	if data.has("palette") and data["palette"] is VfxPalette: return data["palette"] as VfxPalette
	if data.has("palette_preset"):
		var preset_pal: VfxPalette = VFXPalettes.to_vfx_palette(String(data["palette_preset"]))
		if preset_pal != null: return preset_pal
	return null


func _apply_light_palette() -> void:
	if _active_palette == null: return
	if is_instance_valid(formation_light): formation_light.color = _active_palette.light_color
	if is_instance_valid(detonate_light): detonate_light.color = _active_palette.light_color


func _set_lights_state(enabled_flag: bool, energy_val: float) -> void:
	if is_instance_valid(formation_light):
		formation_light.enabled = enabled_flag
		formation_light.energy = energy_val
	if is_instance_valid(detonate_light):
		detonate_light.enabled = enabled_flag
		detonate_light.energy = energy_val


func _update_stage_transitions() -> void:
	if _elapsed >= TIME_UNFOLD_END and _phase < Phase.RAIN:
		_phase = Phase.RAIN
		phase_changed.emit(Phase.RAIN)
		_fire_stage_event(&"rain_start")
	if _elapsed >= TIME_MASTER_DROP: _fire_stage_event(&"master_drop")
	if _elapsed >= TIME_DETONATE_PHASE and _phase < Phase.DETONATE:
		_phase = Phase.DETONATE
		phase_changed.emit(Phase.DETONATE)
	if _elapsed >= TIME_MASTER_SLAM and _fire_stage_event(&"master_slam") and is_instance_valid(screen_vfx):
		screen_vfx.trigger_white_flash(0.36, 0.065, _get_flash_color())
	if _elapsed >= TIME_DETONATE_BURST and _fire_stage_event(&"detonate") and is_instance_valid(screen_vfx):
		screen_vfx.trigger_shockwave(global_position, 0.30, 0.62, 0.011)
	if _elapsed >= TIME_DISSOLVE_START and _phase < Phase.DISSOLVE:
		_phase = Phase.DISSOLVE
		phase_changed.emit(Phase.DISSOLVE)
		_fire_stage_event(&"dissolve_start")
		_atmosphere_darkened = false
		atmosphere_darken_requested.emit(Color.WHITE, 0.54)


func _fire_stage_event(event_tag: StringName) -> bool:
	if _fired_events.has(event_tag): return false
	_fired_events[event_tag] = true
	if is_instance_valid(_visual) and _visual.has_method(&"trigger_stage_event"):
		_visual.call(&"trigger_stage_event", event_tag, _elapsed)
	return true


func _process_hit_cues() -> void:
	if timing == null: return
	for cue in timing.get_hits_in_window(_prev_elapsed, _elapsed):
		hit_cue_requested.emit(cue)
		if cue.tag != &"cast": _apply_area_hit(cue)


func _apply_area_hit(cue: VFXHitCue) -> void:
	if not is_instance_valid(damage_area): return
	var hit_targets: Array[Node] = []
	var skin_override: StringName = _compute_skin_override(cue.skin)
	for area in damage_area.get_overlapping_areas():
		if not is_instance_valid(area): continue
		if is_instance_valid(_caster) and (area == _caster or _caster.is_ancestor_of(area)): continue
		if area.has_method(&"apply_hit_cue"): area.call(&"apply_hit_cue", cue, skin_override)
		hit_targets.append(area)
	if not hit_targets.is_empty(): targets_hit.emit(hit_targets, cue)


func _update_lights() -> void:
	var base_e: float = (_active_palette.light_energy if _active_palette != null else 1.45) * _light_scale
	if is_instance_valid(formation_light):
		var fm: float = 0.0
		if _elapsed < TIME_UNFOLD_END:
			var u: float = _seg(_elapsed, 0.0, TIME_UNFOLD_END)
			fm = 0.82 * (1.0 - pow(1.0 - u, 3.0))
		elif _elapsed < TIME_MASTER_DROP:
			fm = 0.78 + sin(_elapsed * 10.5) * 0.12
		elif _elapsed < TIME_DETONATE_BURST:
			fm = lerpf(0.85, 1.15, _seg(_elapsed, TIME_MASTER_DROP, TIME_DETONATE_BURST))
		elif _elapsed < TIME_DISSOLVE_START:
			fm = lerpf(1.15, 0.65, _seg(_elapsed, TIME_DETONATE_BURST, TIME_DISSOLVE_START))
		elif _elapsed < TIME_LIGHT_FADE_END:
			var u: float = _seg(_elapsed, TIME_DISSOLVE_START, TIME_LIGHT_FADE_END)
			fm = 0.65 * (1.0 - u) * (1.0 - u)
		formation_light.energy = base_e * maxf(0.0, fm)
	if is_instance_valid(detonate_light):
		var dm: float = 0.0
		if _elapsed >= TIME_MASTER_DROP and _elapsed < TIME_MASTER_SLAM:
			dm = 0.55 * _seg(_elapsed, TIME_MASTER_DROP, TIME_MASTER_SLAM)
		elif _elapsed >= TIME_MASTER_SLAM and _elapsed < TIME_DETONATE_BURST:
			dm = lerpf(0.55, 1.55, _seg(_elapsed, TIME_MASTER_SLAM, TIME_DETONATE_BURST))
		elif _elapsed >= TIME_DETONATE_BURST and _elapsed < TIME_FLASH_HOLD_END:
			dm = lerpf(1.55, 1.40, _seg(_elapsed, TIME_DETONATE_BURST, TIME_FLASH_HOLD_END))
		elif _elapsed >= TIME_FLASH_HOLD_END and _elapsed < TIME_LIGHT_FADE_END:
			var u: float = _seg(_elapsed, TIME_FLASH_HOLD_END, TIME_LIGHT_FADE_END)
			dm = 1.40 * (1.0 - u) * (1.0 - u)
		detonate_light.energy = base_e * maxf(0.0, dm)


func _sync_visual() -> void:
	if is_instance_valid(_visual) and _visual.has_method(&"sync_timeline"):
		_visual.call(&"sync_timeline", _elapsed, _phase, _speed_scale)


func _is_visual_finished() -> bool:
	return not is_instance_valid(_visual) or not _visual.has_method(&"is_particles_finished") or bool(_visual.call(&"is_particles_finished"))


func _finish_and_recycle() -> void:
	if _recycled: return
	_recycled = true
	_active = false
	_release_visual()
	if not get_meta(&"_pool_managed", false): deactivate_to_pool()
	pool_finished.emit(self)


func _release_visual() -> void:
	if not is_instance_valid(_visual):
		_visual = null
		_owns_visual = false
		return
	var vis: Node = _visual
	var owned: bool = _owns_visual
	_visual = null
	_owns_visual = false
	if vis.get_meta(&"_pool_managed", false):
		VFXPool.recycle(vis)
	else:
		if vis.has_method(&"deactivate_to_pool"): vis.call(&"deactivate_to_pool")
		if owned: vis.queue_free()


func _seg(t: float, a: float, b: float) -> float:
	return clampf((t - a) / maxf(0.0001, b - a), 0.0, 1.0)


func _is_cool_palette() -> bool:
	return _active_palette != null and _active_palette.light_color.b > _active_palette.light_color.r + 0.15


func _get_flash_color() -> Color:
	return FLASH_COLOR_COOL if _is_cool_palette() else FLASH_COLOR_DEFAULT


func _compute_skin_override(base_skin: StringName) -> StringName:
	return &"ice" if (_is_cool_palette() and (base_skin == &"char" or base_skin == &"holy")) else &""


func _compute_darken_color(brightness: float) -> Color:
	var tint_src: Color = _active_palette.light_color if _active_palette != null else Color(1.0, 0.62, 0.22, 1.0)
	var tinted: Color = Color(brightness, brightness, brightness, 1.0) * tint_src.lerp(Color.WHITE, 0.58)
	return Color(tinted.r, tinted.g, tinted.b, 1.0)
