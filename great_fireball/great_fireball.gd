class_name GreatFireball
extends Area2D

## 仅在碰撞命中物体时发出，外部战斗系统可连接此信号处理范围伤害或镜头震动
signal exploded(hit_position: Vector2, hit_target: Node)
## 生命周期结束后发出，通知 VFXPool 自动回收
signal pool_finished(node: Node)

enum State { LAUNCHING, FLYING, EXPLODING, DESPAWNING }

const VISUAL_SCENE := preload("./great_fireball_visual.tscn")
const FORGING_SPARK_SCENE := preload("./forging_spark.tscn")
const FORGING_SPARK_VISUAL_SCENE := preload("./forging_spark_visual.tscn")

const OCCLUSION_RAYS := 64
const EXPLOSION_MAX_RADIUS := 64.0

@export_group("Timeline")
## 发射阶段时长（0.0s - 0.20s）：喷口短暂锁定嘴部，火球迅速膨胀成型
@export var launch_duration: float = 0.20
## 脱离收束时长：发射结束后 0.09s 内火流急速收束消失，化为纯椭圆流线火球
@export var detach_duration: float = 0.09
## 未碰撞时的安全销毁时长上限（仅静默回收，不会触发爆炸）
@export var max_lifetime: float = 5.0
## 命中瞬间的星芒白光闪烁时长
@export var flash_duration: float = 0.055
## 爆炸扩散火环与冲击云团时长
@export var explode_duration: float = 0.52

@export_group("Movement & Collision")
## 发射膨胀期火球头部向前冲出的速度（像素/秒）
@export var launch_expand_speed: float = 210.0
## 飞行期高速推进速度（像素/秒）
@export var flight_speed: float = 235.0
## 未碰撞时的最大飞行距离（超过 2 倍屏宽后静默回收，不爆炸）
@export var max_flight_distance: float = 960.0
## 收束完成后喷口缩回的局部 X 位置（负值）
@export var retracted_nozzle_x: float = -14.0
## 发射初始碰撞半径（像素）
@export var launch_radius: float = 6.0
## 成型后飞行碰撞半径（像素，匹配修长椭圆半高）
@export var flight_radius: float = 16.0
## 单独运行本场景测试（F6）时自动向右发射
@export var auto_launch: bool = true

@export_group("PointLight2D Flicker")
@export var light_flicker_fps: float = 16.0
@export var base_light_energy: float = 1.45
@export var impact_light_energy: float = 4.20
@export var base_light_scale: float = 1.90

@export_group("Forging Sparks")
## 碰撞后迸溅出的独立物理火星数量范围（打铁火花感）
@export var min_forging_sparks: int = 4
@export var max_forging_sparks: int = 6
@export var forging_spark_speed_min: float = 175.0
@export var forging_spark_speed_max: float = 315.0

const COL_CORE := Color("#FFF7D6")
const COL_YELLOW := Color("#FFCC33")
const COL_ORANGE := Color("#FF661A")
const COL_RED := Color("#B31B1B")

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var fire_light: PointLight2D = $FireLight
@onready var visual_sync: RemoteTransform2D = $VisualSync

var _state: State = State.LAUNCHING
var _direction: Vector2 = Vector2.RIGHT
var _origin_pos: Vector2 = Vector2.ZERO
var _launch_end_nozzle_x: float = -52.0
var _jet_retracted: bool = false
var _caster: Node = null
var _vfx_layer: PixelVFXLayer = null
var _visual: GreatFireballVisual = null
var _launched: bool = false

var _elapsed: float = 0.0
var _explode_elapsed: float = 0.0
var _despawn_elapsed: float = 0.0
var _flicker_accum: float = 0.0
var _cleanup_delay: float = 0.95
var _despawn_delay: float = 0.70

var _last_impact_pos: Vector2 = Vector2.ZERO
var _last_impact_normal: Vector2 = Vector2.LEFT

var _circle_shape: CircleShape2D
var _is_pooled: bool = false


func _ready() -> void:
	# 独立拷贝碰撞形状，避免同时发射多个火球时共享半径串台
	if collision_shape.shape is CircleShape2D:
		_circle_shape = collision_shape.shape.duplicate() as CircleShape2D
		collision_shape.shape = _circle_shape

	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

	if _launched:
		_start_sequence()
	elif auto_launch and not get_meta(&"_pool_managed", false):
		if get_parent() == get_tree().root and global_position == Vector2.ZERO:
			global_position = Vector2(80.0, 135.0)
		launch(Vector2.RIGHT)


func _exit_tree() -> void:
	# 非池化独立实例销毁时清理视觉子节点；池化实例交由 VFXPool.tree_exiting 统一清理
	if not _is_pooled and is_instance_valid(_visual) and _visual.get_parent() != self:
		if is_instance_valid(visual_sync):
			visual_sync.remote_path = NodePath()
		_visual.queue_free()
		_visual = null


## 对象池出池激活（由 VFXPool.spawn_paired 调用）
func activate_from_pool(data: Dictionary) -> void:
	_is_pooled = true

	var spawn_pos: Vector2 = data.get("position", global_position) as Vector2
	var raw_dir: Vector2 = data.get("direction", Vector2.RIGHT) as Vector2
	_direction = raw_dir.normalized() if raw_dir.length_squared() > 0.0 else Vector2.RIGHT
	_caster = data.get("caster", null) as Node
	_vfx_layer = data.get("vfx_layer", null) as PixelVFXLayer
	var passed_visual: GreatFireballVisual = data.get("visual", null) as GreatFireballVisual
	if is_instance_valid(passed_visual):
		_visual = passed_visual

	_begin_launch_sequence(spawn_pos, true)


func _begin_launch_sequence(spawn_pos: Vector2, is_pooled_activation: bool) -> void:
	_state = State.LAUNCHING
	_elapsed = 0.0
	_explode_elapsed = 0.0
	_despawn_elapsed = 0.0
	_flicker_accum = 0.0
	_jet_retracted = false
	_launch_end_nozzle_x = -10.0
	_last_impact_pos = Vector2.ZERO
	_last_impact_normal = Vector2.LEFT
	_launched = true

	# 1. 先归位与重置缩放/旋转，防止从上次爆炸点发生误碰撞或粒子拉丝
	_origin_pos = spawn_pos
	rotation = _direction.angle()
	scale = Vector2.ONE
	global_position = _origin_pos + _direction * 10.0

	if _circle_shape:
		_circle_shape.radius = launch_radius

	# 2. 绑定并激活纯视觉节点（先归位 + reset Shader + 恢复可见 + restart 粒子）
	_ensure_visual()
	if visual_sync.remote_path != NodePath():
		visual_sync.force_update_cache()
	_visual.activate_from_pool({
		"position": global_position,
		"rotation": rotation,
		"nozzle_x": -10.0,
	})

	if is_pooled_activation:
		# 3. 恢复自身可见性与处理模式
		visible = true
		process_mode = Node.PROCESS_MODE_INHERIT

		# 4. 延迟开启碰撞与光照，避免复用首帧在旧位置产生幻影碰撞或白闪
		collision_shape.set_deferred(&"disabled", false)
		set_deferred(&"monitoring", true)
		set_deferred(&"monitorable", true)
		fire_light.enabled = false
		call_deferred(&"_enable_launch_light")
	else:
		collision_shape.disabled = false
		monitoring = true
		monitorable = true
		_enable_launch_light()


func _enable_launch_light() -> void:
	if not _launched or _state != State.LAUNCHING:
		return
	fire_light.color = COL_YELLOW
	fire_light.energy = base_light_energy * 0.45
	fire_light.texture_scale = base_light_scale * 0.55
	fire_light.enabled = true


## 对象池入池休眠（由 VFXPool.recycle 调用）
func deactivate_to_pool() -> void:
	_launched = false
	_state = State.LAUNCHING
	_caster = null
	_vfx_layer = null
	_elapsed = 0.0
	_explode_elapsed = 0.0
	_despawn_elapsed = 0.0
	_flicker_accum = 0.0

	fire_light.enabled = false
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)
	if is_instance_valid(collision_shape):
		collision_shape.set_deferred(&"disabled", true)

	if is_instance_valid(visual_sync):
		visual_sync.remote_path = NodePath()

	if is_instance_valid(_visual):
		var vis: GreatFireballVisual = _visual
		_visual = null
		if vis.get_parent() != self:
			VFXPool.recycle(vis)
		else:
			vis.deactivate_to_pool()

	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func _finish_lifecycle() -> void:
	if _is_pooled:
		pool_finished.emit(self)
	else:
		queue_free()


## 对外发射入口：可将纯视觉节点自动生成到 PixelVFXLayer 中，保留碰撞体与点光源在主世界
func launch(dir: Vector2, caster: Node = null, vfx_layer: PixelVFXLayer = null) -> void:
	_direction = dir.normalized() if dir.length_squared() > 0.0 else Vector2.RIGHT
	_caster = caster
	_vfx_layer = vfx_layer
	_launched = true
	if is_node_ready():
		_start_sequence()


func _bind_visual_sync(target: GreatFireballVisual) -> void:
	if is_instance_valid(target) and target.get_parent() != self:
		visual_sync.use_global_coordinates = true
		visual_sync.update_position = true
		visual_sync.update_rotation = true
		visual_sync.update_scale = false
		visual_sync.remote_path = visual_sync.get_path_to(target)
	else:
		visual_sync.remote_path = NodePath()


func _ensure_visual() -> void:
	if not is_instance_valid(_visual):
		var target_layer := _vfx_layer
		if not is_instance_valid(target_layer):
			target_layer = get_tree().get_first_node_in_group(&"pixel_vfx_layer") as PixelVFXLayer

		if is_instance_valid(target_layer):
			_visual = target_layer.spawn_vfx(VISUAL_SCENE, global_position, rotation) as GreatFireballVisual
		else:
			# 单独 F6 运行此场景时的回退：直接挂在自身下方预览
			_visual = VISUAL_SCENE.instantiate() as GreatFireballVisual
			add_child(_visual)

	_bind_visual_sync(_visual)
	_cleanup_delay = maxf(explode_duration, _visual.get_max_explosion_particle_lifetime()) + 0.12


func _start_sequence() -> void:
	_begin_launch_sequence(global_position, false)


func _physics_process(delta: float) -> void:
	if not _launched:
		return

	match _state:
		State.LAUNCHING:
			_process_launching(delta)
		State.FLYING:
			_process_flying(delta)
		State.EXPLODING:
			_process_exploding(delta)
		State.DESPAWNING:
			_process_despawning(delta)


func _process_launching(delta: float) -> void:
	_elapsed += delta
	var t := clampf(_elapsed / maxf(launch_duration, 0.001), 0.0, 1.0)
	var ease_t := 1.0 - pow(1.0 - t, 2.0)

	var cur_speed := lerpf(launch_expand_speed, flight_speed, t)
	global_position += _direction * cur_speed * delta

	var local_nozzle_x := clampf(-(global_position - _origin_pos).dot(_direction), -98.0, -10.0)
	_launch_end_nozzle_x = local_nozzle_x
	var jet_pres := 1.0 - smoothstep(0.75, 1.0, t) * 0.15

	if _circle_shape:
		_circle_shape.radius = lerpf(launch_radius, flight_radius, ease_t)

	if is_instance_valid(_visual):
		_visual.update_launch(ease_t, local_nozzle_x, jet_pres)

	_update_active_light_flicker(delta, lerpf(0.55, 1.0, ease_t))

	if _elapsed >= launch_duration:
		_state = State.FLYING
		if _circle_shape:
			_circle_shape.radius = flight_radius
		if is_instance_valid(_visual):
			_visual.enter_flight(local_nozzle_x, 0.85)


func _process_flying(delta: float) -> void:
	_elapsed += delta
	global_position += _direction * flight_speed * delta

	# 飞行初段 0.09s 内迅速收束断离火流，此后完全保持纯椭圆流线型飞行态
	if not _jet_retracted and is_instance_valid(_visual):
		var retract_t := clampf((_elapsed - launch_duration) / maxf(detach_duration, 0.001), 0.0, 1.0)
		var jet_pres := pow(1.0 - retract_t, 1.5) * 0.85
		var local_nozzle_x := lerpf(_launch_end_nozzle_x, retracted_nozzle_x, retract_t)
		if retract_t >= 1.0:
			jet_pres = 0.0
			local_nozzle_x = retracted_nozzle_x
			_jet_retracted = true
		_visual.update_flight_tail(jet_pres, local_nozzle_x)

	_update_active_light_flicker(delta, 1.0)

	# 未碰到物体时持续正常飞行，动态适配宽屏/超宽屏视口宽度后再静默回收（不爆炸）
	var dynamic_max_dist := maxf(max_flight_distance, get_viewport_rect().size.x + 160.0)
	if _elapsed >= max_lifetime or global_position.distance_to(_origin_pos) >= dynamic_max_dist:
		_start_silent_despawn()


func _start_silent_despawn() -> void:
	if _state == State.EXPLODING or _state == State.DESPAWNING:
		return
	_state = State.DESPAWNING
	_despawn_elapsed = 0.0

	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)
	fire_light.enabled = false

	if is_instance_valid(_visual):
		_despawn_delay = _visual.stop_silently() + 0.10
	else:
		_despawn_delay = 0.0


func _process_despawning(delta: float) -> void:
	_despawn_elapsed += delta
	if _despawn_elapsed >= _despawn_delay:
		_finish_lifecycle()


func _process_exploding(delta: float) -> void:
	_explode_elapsed += delta

	# 1. 短暂星芒白光闪烁（0.0s ~ flash_duration）
	var is_flashing := _explode_elapsed < flash_duration

	# 2. 驱动视觉节点扩散火环与重型爆裂云团
	var exp_t := clampf(_explode_elapsed / maxf(explode_duration, 0.001), 0.0, 1.0)
	if is_instance_valid(_visual):
		_visual.update_explosion(exp_t, is_flashing)

	# 3. 强冲击阶梯式主世界灯光爆闪与冷却衰减
	if is_flashing:
		fire_light.color = COL_CORE
		fire_light.energy = impact_light_energy
		fire_light.texture_scale = base_light_scale * 1.65
	elif exp_t < 1.0:
		var steps := 5.0
		var stepped_decay := floorf((1.0 - exp_t) * steps) / steps
		fire_light.energy = base_light_energy * 1.65 * stepped_decay
		fire_light.texture_scale = lerpf(base_light_scale * 1.55, base_light_scale * 0.85, exp_t)
		if exp_t < 0.30:
			fire_light.color = COL_YELLOW
		elif exp_t < 0.65:
			fire_light.color = COL_ORANGE
		else:
			fire_light.color = COL_RED
	else:
		fire_light.enabled = false

	# 4. 等待所有飞溅火星与烟雾自然消散后回收/释放节点
	if _explode_elapsed >= _cleanup_delay:
		_finish_lifecycle()


## 阶梯抽帧式 PointLight2D 火焰闪烁（与 Shader 16 FPS 同步呼吸感）
func _update_active_light_flicker(delta: float, intensity_mult: float) -> void:
	_flicker_accum += delta
	var step_interval := 1.0 / maxf(light_flicker_fps, 1.0)
	if _flicker_accum < step_interval:
		return
	_flicker_accum -= step_interval

	var energy_levels := [0.85, 1.0, 1.18]
	var pick: float = energy_levels[randi() % energy_levels.size()]
	fire_light.energy = base_light_energy * intensity_mult * pick
	fire_light.texture_scale = base_light_scale * intensity_mult * (0.94 + 0.06 * (randi() % 3))
	fire_light.color = COL_YELLOW if (randi() % 3 != 0) else COL_ORANGE


func _build_world_exclude_rids() -> Array[RID]:
	var exclude: Array[RID] = [get_rid()]
	if is_instance_valid(_caster) and _caster is CollisionObject2D:
		exclude.append((_caster as CollisionObject2D).get_rid())
	return exclude


## 用短距射线获取精确撞击点与表面法线，把爆炸中心紧贴墙面/地面外侧 2.5px
func _probe_impact_surface() -> Dictionary:
	var space_state := get_world_2d().direct_space_state
	var start_pos := global_position - _direction * (flight_radius + 6.0)
	var end_pos := global_position + _direction * (flight_radius + 14.0)
	var query := PhysicsRayQueryParameters2D.create(start_pos, end_pos, 1, _build_world_exclude_rids())
	var hit := space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_normal: Vector2 = (hit["normal"] as Vector2).normalized()
		var hit_pos: Vector2 = (hit["position"] as Vector2) + hit_normal * 2.5
		return { "position": hit_pos, "normal": hit_normal, "hit_world": true }
	return { "position": global_position, "normal": -_direction, "hit_world": false }


## 爆炸首帧发射 64 条世界坐标短射线，生成极坐标遮挡距离表传给 Shader
func _sample_explosion_occlusion(center: Vector2) -> PackedFloat32Array:
	var dists := PackedFloat32Array()
	dists.resize(OCCLUSION_RAYS)
	var space_state := get_world_2d().direct_space_state
	var exclude := _build_world_exclude_rids()

	for i in range(OCCLUSION_RAYS):
		var angle := -PI + (float(i) + 0.5) / float(OCCLUSION_RAYS) * TAU
		var ray_dir := Vector2.from_angle(angle)
		var query := PhysicsRayQueryParameters2D.create(
			center,
			center + ray_dir * EXPLOSION_MAX_RADIUS,
			1,
			exclude
		)
		var hit := space_state.intersect_ray(query)
		if not hit.is_empty():
			var d := center.distance_to(hit["position"] as Vector2) + 1.5
			dists[i] = clampf(d / EXPLOSION_MAX_RADIUS, 0.0, 1.0)
		else:
			dists[i] = 1.0
	return dists


func trigger_explosion(hit_target: Node) -> void:
	if _state == State.EXPLODING or _state == State.DESPAWNING:
		return
	_state = State.EXPLODING
	_explode_elapsed = 0.0

	# 立即关闭飞行碰撞检测（deferred 避免在物理回调内报错）
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)

	var impact := _probe_impact_surface()
	_last_impact_pos = impact["position"] as Vector2
	_last_impact_normal = impact["normal"] as Vector2

	# 将爆炸中心贴合至真实表面外侧，并归零旋转使 GLSL atan(pos.y, pos.x) 与世界射线角度 1:1 对齐
	global_position = _last_impact_pos
	rotation = 0.0

	if is_instance_valid(_visual):
		_visual.global_position = global_position
		_visual.rotation = 0.0
		if visual_sync.remote_path != NodePath():
			visual_sync.force_update_cache()

	var occ := _sample_explosion_occlusion(_last_impact_pos)
	if is_instance_valid(_visual):
		_visual.trigger_explosion(_last_impact_normal, occ)

	call_deferred(&"_spawn_forging_sparks")

	fire_light.color = COL_CORE
	fire_light.energy = impact_light_energy
	fire_light.texture_scale = base_light_scale * 1.65

	exploded.emit(_last_impact_pos, hit_target)


func _spawn_forging_sparks() -> void:
	var host := get_parent()
	if not is_instance_valid(host):
		return

	var target_layer := _vfx_layer
	if not is_instance_valid(target_layer):
		target_layer = get_tree().get_first_node_in_group(&"pixel_vfx_layer") as PixelVFXLayer

	var count := randi_range(min_forging_sparks, max_forging_sparks)
	# 已提前退到碰撞表面外侧 2.5px，无需再硬编码反向偏移
	var spawn_base := _last_impact_pos
	var base_angle := _last_impact_normal.angle()
	var is_side_wall := absf(_last_impact_normal.y) < 0.4

	# 以撞击法线为中心在 ±72° 扇形内分层取角，保证火星顺着表面法线向开放空间迸溅
	var spread_half := deg_to_rad(72.0)
	var step := (spread_half * 2.0) / float(maxi(count, 1))

	for i in range(count):
		var spawn_pos: Vector2 = spawn_base + _last_impact_normal * 1.5 + Vector2(randf_range(-2.0, 2.0), randf_range(-3.0, 3.0))

		var rel_angle: float = -spread_half + step * (float(i) + 0.5) + randf_range(-0.14, 0.14)
		var dir: Vector2 = Vector2.from_angle(base_angle + rel_angle)
		if is_side_wall and dir.y > 0.0:
			# 撞侧墙时将朝下的部分角度轻微上扬，拉出更漂亮的弹地弧线
			dir = Vector2(dir.x, -absf(dir.y) * 0.55).normalized()

		var speed: float = randf_range(forging_spark_speed_min, forging_spark_speed_max)
		var life: float = randf_range(0.85, 1.35)
		if _is_pooled:
			VFXPool.spawn_paired(
				FORGING_SPARK_SCENE,
				FORGING_SPARK_VISUAL_SCENE,
				spawn_pos,
				dir,
				{
					"velocity": dir * speed,
					"lifetime": life,
					"vfx_layer": target_layer,
				}
			)
		else:
			var spark := FORGING_SPARK_SCENE.instantiate() as ForgingSpark
			host.add_child(spark)
			spark.global_position = spawn_pos
			spark.launch(dir * speed, target_layer, life)


func _on_body_entered(body: Node2D) -> void:
	if body == _caster:
		return
	trigger_explosion(body)


func _on_area_entered(area: Area2D) -> void:
	if area == _caster or (is_instance_valid(_caster) and area.owner == _caster):
		return
	trigger_explosion(area)
