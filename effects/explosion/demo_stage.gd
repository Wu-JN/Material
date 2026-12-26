extends Node2D

## 爆裂魔法（Explosion）独立预览与交互测试舞台
## [Space] 默认靶心释放  |  [左键点击] 鼠标目标点释放  |  [R] 中途打断并验证兜底复位

const EXPLOSION_LOGIC_SCENE: PackedScene = preload("./explosion.tscn")
const EXPLOSION_VISUAL_SCENE: PackedScene = preload("./explosion_visual.tscn")

const PHASE_NAMES: Array[String] = ["IDLE", "CHANTING", "COLLAPSE", "DETONATION", "DISSOLVE"]
const DEFAULT_TARGET: Vector2 = Vector2(285.0, 204.0)

@onready var main_camera: Camera2D = $MainCamera
@onready var world_modulate: CanvasModulate = $WorldModulate
@onready var stage_director: VFXStageDirector = $StageDirector
@onready var pixel_vfx_layer: PixelVFXLayer = $PixelVFXLayer
@onready var target_reticle: Node2D = $TargetReticle
@onready var enemies_root: Node2D = $Enemies
@onready var world_root: Node2D = $WorldRoot
@onready var status_label: Label = $DebugHUD/Margin/StatusLabel

var _active_explosion: ExplosionLogic = null
var _current_phase_name: String = "IDLE"
var _last_hit_count: int = 0
var _cast_count: int = 0
var _dummy_flash_timers: Dictionary = {}
var _dummy_base_pos: Dictionary = {}


func _ready() -> void:
	# 仅在本舞台开启离屏 SubViewport 的 HDR 2D，突出魔法阵与火柱辉光（不影响 common 默认行为）
	if is_instance_valid(pixel_vfx_layer) and is_instance_valid(pixel_vfx_layer.sub_viewport):
		pixel_vfx_layer.sub_viewport.use_hdr_2d = true

	VFXPool.register_world_root(world_root)
	# 常驻 1 实例复用
	VFXPool.prewarm(EXPLOSION_LOGIC_SCENE, 1, false)
	VFXPool.prewarm(EXPLOSION_VISUAL_SCENE, 1, true)

	target_reticle.global_position = DEFAULT_TARGET
	for child: Node in enemies_root.get_children():
		if child is Node2D:
			var n2d: Node2D = child as Node2D
			_dummy_base_pos[n2d] = n2d.position

	_update_hud()


func _exit_tree() -> void:
	if is_instance_valid(stage_director):
		stage_director.reset_all()


func _process(delta: float) -> void:
	var keys: Array = _dummy_flash_timers.keys()
	for key: Variant in keys:
		var dummy: Node2D = key as Node2D
		if not is_instance_valid(dummy):
			_dummy_flash_timers.erase(key)
			continue
		var remain: float = float(_dummy_flash_timers[key]) - delta
		if remain <= 0.0:
			_dummy_flash_timers.erase(key)
			dummy.modulate = Color.WHITE
			if _dummy_base_pos.has(dummy):
				dummy.position = _dummy_base_pos[dummy] as Vector2
		else:
			_dummy_flash_timers[key] = remain
			dummy.modulate = Color(3.0, 2.2, 1.8, 1.0) if int(remain * 25.0) % 2 == 0 else Color(1.0, 0.45, 0.35, 1.0)
			if _dummy_base_pos.has(dummy):
				var base_p: Vector2 = _dummy_base_pos[dummy] as Vector2
				dummy.position = base_p + Vector2(roundf(sin(remain * 90.0) * 3.0), 0.0)

	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_SPACE:
				cast_explosion(DEFAULT_TARGET)
			elif ke.keycode == KEY_R:
				interrupt_explosion()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var world_pos: Vector2 = get_global_mouse_position()
			cast_explosion(world_pos)


## 在目标世界坐标释放完整爆裂魔法（自动先回收旧实例以实现严格 1 实例复用与安全打断）
func cast_explosion(target_pos: Vector2) -> ExplosionLogic:
	interrupt_explosion()

	target_reticle.global_position = target_pos.round()
	var node: Node = VFXPool.spawn_paired(
		EXPLOSION_LOGIC_SCENE,
		EXPLOSION_VISUAL_SCENE,
		target_pos.round(),
		Vector2.RIGHT,
		{}
	)
	var explosion: ExplosionLogic = node as ExplosionLogic
	if not is_instance_valid(explosion):
		return null

	_active_explosion = explosion
	_cast_count += 1
	_last_hit_count = 0

	var is_first_bind: bool = not explosion.phase_changed.is_connected(_on_explosion_phase_changed)
	stage_director.bind_vfx_signals(explosion)
	if is_first_bind:
		explosion.phase_changed.connect(_on_explosion_phase_changed)
		# 首次出池时 CHANTING 信号已在 spawn_paired 内部发出，补同步一次环境压暗、拉远与阶段名
		_on_explosion_phase_changed(int(explosion.get_current_phase()))
		stage_director.request_atmosphere_darken(explosion.darken_color, minf(1.5, explosion.chant_duration))
		stage_director.request_camera_zoom(explosion.zoom_out_scale, minf(1.7, explosion.chant_duration))
	if not explosion.detonation_hit.is_connected(_on_explosion_detonation_hit):
		explosion.detonation_hit.connect(_on_explosion_detonation_hit)
	if not explosion.pool_finished.is_connected(_on_explosion_pool_finished):
		explosion.pool_finished.connect(_on_explosion_pool_finished)

	_update_hud()
	return explosion


## 主动打断当前演出并触发完整兜底复位
func interrupt_explosion() -> void:
	if is_instance_valid(_active_explosion):
		var old_exp: ExplosionLogic = _active_explosion
		_active_explosion = null
		VFXPool.recycle(old_exp)
	stage_director.reset_all()
	_current_phase_name = "IDLE"
	_update_hud()


func _on_explosion_phase_changed(phase: int) -> void:
	if phase >= 0 and phase < PHASE_NAMES.size():
		_current_phase_name = PHASE_NAMES[phase]
	_update_hud()


func _on_explosion_detonation_hit(_center: Vector2, _radius: float, hit_targets: Array[Node]) -> void:
	_last_hit_count = hit_targets.size()
	for target: Node in hit_targets:
		if target is Node2D:
			_dummy_flash_timers[target as Node2D] = 0.65
	_update_hud()


func _on_explosion_pool_finished(node: Node) -> void:
	if node == _active_explosion:
		_active_explosion = null
	_current_phase_name = "IDLE"
	_update_hud()


func _update_hud() -> void:
	if not is_instance_valid(status_label):
		return
	var logic_pool: int = VFXPool.get_pool_count(EXPLOSION_LOGIC_SCENE)
	var visual_pool: int = VFXPool.get_pool_count(EXPLOSION_VISUAL_SCENE)
	status_label.text = "[Space / Click] Cast   [R] Interrupt\nPhase: %s | Casts: %d | Hits: %d | Pool(L/V): %d/%d" % [
		_current_phase_name,
		_cast_count,
		_last_hit_count,
		logic_pool,
		visual_pool,
	]
