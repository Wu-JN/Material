class_name VFXStageDirector
extends Node

## 通用舞台演出导演器（环境压暗 / 镜头缩放 / 整数像素震屏 / 防卡死真实时钟顿帧）
## 可直接挂载在任意关卡下，通过鸭子类型信号协议自动绑定特效节点，无需 Autoload。

@export var camera: Camera2D
@export var canvas_modulate: CanvasModulate
@export var base_camera_zoom: Vector2 = Vector2.ONE
@export var base_modulate_color: Color = Color.WHITE
@export var auto_capture_base_on_ready: bool = true
## > 0 时锁定整数震屏随机种子，便于联系表与回归测试逐帧确定性复现
@export var deterministic_shake_seed: int = 0

var _modulate_tween: Tween = null
var _zoom_tween: Tween = null

var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_elapsed: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _hitstop_active: bool = false
var _hitstop_end_usec: int = 0


func _ready() -> void:
	_reset_rng()
	# 确保相机缩放与震屏在 PixelVFXLayer (process_priority = 100) 同步前完成
	process_priority = 0
	if auto_capture_base_on_ready:
		if is_instance_valid(camera):
			base_camera_zoom = camera.zoom
		if is_instance_valid(canvas_modulate):
			base_modulate_color = canvas_modulate.color


func _exit_tree() -> void:
	reset_all()


func _process(delta: float) -> void:
	_update_hitstop()
	_update_camera_shake(delta)


## 按鸭子类型协议绑定特效节点信号（自动判重，适配对象池复用实例）
func bind_vfx_signals(source: Node) -> void:
	if not is_instance_valid(source):
		return
	_connect_if_present(source, &"atmosphere_darken_requested", request_atmosphere_darken)
	_connect_if_present(source, &"camera_zoom_requested", request_camera_zoom)
	_connect_if_present(source, &"camera_shake_requested", request_camera_shake)
	_connect_if_present(source, &"hitstop_requested", request_hitstop)
	_connect_if_present(source, &"hit_cue_requested", trigger_hit_cue)
	_connect_if_present(source, &"reset_environment_requested", reset_all)


## 按 VFXHitCue 契约一次性触发顿帧与震屏
func trigger_hit_cue(cue: VFXHitCue) -> void:
	if cue == null:
		return
	if cue.freeze_duration > 0.0:
		request_hitstop(cue.freeze_duration, cue.freeze_time_scale)
	if cue.shake_intensity > 0.0 and cue.shake_duration > 0.0:
		request_camera_shake(cue.shake_intensity, cue.shake_duration)


## 平滑压暗或恢复全局 CanvasModulate（duration <= 0 时瞬间切换）
func request_atmosphere_darken(target_color: Color, duration: float) -> void:
	if not is_instance_valid(canvas_modulate):
		return
	_kill_modulate_tween()
	if duration <= 0.0:
		canvas_modulate.color = target_color
		return
	_modulate_tween = create_tween()
	_modulate_tween.set_trans(Tween.TRANS_CUBIC)
	_modulate_tween.set_ease(Tween.EASE_OUT)
	_modulate_tween.tween_property(canvas_modulate, "color", target_color, duration)


## 平滑缩放主相机（相对于 base_camera_zoom 的倍率）
func request_camera_zoom(zoom_scale: float, duration: float) -> void:
	if not is_instance_valid(camera):
		return
	_kill_zoom_tween()
	var target_zoom: Vector2 = base_camera_zoom * maxf(zoom_scale, 0.1)
	if duration <= 0.0:
		camera.zoom = target_zoom
		return
	_zoom_tween = create_tween()
	_zoom_tween.set_trans(Tween.TRANS_CUBIC)
	_zoom_tween.set_ease(Tween.EASE_IN_OUT)
	_zoom_tween.tween_property(camera, "zoom", target_zoom, duration)


## 触发二次衰减整数像素震屏
func request_camera_shake(intensity: float, duration: float) -> void:
	if not is_instance_valid(camera) or intensity <= 0.0 or duration <= 0.0:
		return
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = duration
	_shake_elapsed = 0.0


## 触发基于真实挂钟时间的重顿帧（绝不因 Engine.time_scale 极小而卡死）
func request_hitstop(duration: float, time_scale: float = 0.04) -> void:
	if duration <= 0.0:
		return
	var clamped_scale: float = clampf(time_scale, 0.01, 1.0)
	var target_end_usec: int = Time.get_ticks_usec() + int(duration * 1000000.0)
	if _hitstop_active:
		_hitstop_end_usec = maxi(_hitstop_end_usec, target_end_usec)
		Engine.time_scale = minf(Engine.time_scale, clamped_scale)
		return
	_hitstop_active = true
	_hitstop_end_usec = target_end_usec
	Engine.time_scale = clamped_scale


## 立即复位全部舞台效果（结束回收、中途打断、切图离树兜底）
func reset_all() -> void:
	_kill_modulate_tween()
	_kill_zoom_tween()

	_shake_intensity = 0.0
	_shake_duration = 0.0
	_shake_elapsed = 0.0
	_reset_rng()

	if _hitstop_active or not is_equal_approx(Engine.time_scale, 1.0):
		_hitstop_active = false
		_hitstop_end_usec = 0
		Engine.time_scale = 1.0

	if is_instance_valid(canvas_modulate):
		canvas_modulate.color = base_modulate_color
	if is_instance_valid(camera):
		camera.zoom = base_camera_zoom
		camera.offset = Vector2.ZERO


func _update_hitstop() -> void:
	if not _hitstop_active:
		return
	if Time.get_ticks_usec() >= _hitstop_end_usec:
		_hitstop_active = false
		_hitstop_end_usec = 0
		Engine.time_scale = 1.0


func _update_camera_shake(delta: float) -> void:
	if _shake_intensity <= 0.0 or _shake_duration <= 0.0:
		return
	if not is_instance_valid(camera):
		_shake_intensity = 0.0
		return

	# 使用真实时间近似步进防止顿帧期间震屏僵死，结束后归零 offset
	var safe_scale: float = maxf(Engine.time_scale, 0.05)
	_shake_elapsed += delta / safe_scale
	if _shake_elapsed >= _shake_duration:
		_shake_intensity = 0.0
		_shake_duration = 0.0
		_shake_elapsed = 0.0
		camera.offset = Vector2.ZERO
		return

	var remain: float = 1.0 - clampf(_shake_elapsed / _shake_duration, 0.0, 1.0)
	var amp: float = _shake_intensity * remain * remain
	var raw_offset: Vector2 = Vector2(
		_rng.randf_range(-amp, amp),
		_rng.randf_range(-amp, amp)
	)
	camera.offset = raw_offset.round()


func _connect_if_present(source: Node, sig_name: StringName, callback: Callable) -> void:
	if source.has_signal(sig_name) and not source.is_connected(sig_name, callback):
		source.connect(sig_name, callback)


func _reset_rng() -> void:
	if deterministic_shake_seed > 0:
		_rng.seed = deterministic_shake_seed
	else:
		_rng.randomize()


func _kill_modulate_tween() -> void:
	if _modulate_tween != null and _modulate_tween.is_valid():
		_modulate_tween.kill()
	_modulate_tween = null


func _kill_zoom_tween() -> void:
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
	_zoom_tween = null
