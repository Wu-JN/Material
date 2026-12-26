class_name GreatFireballVisual
extends Node2D

## 供 VFXPool 对象池自动监听回收（若由 GreatFireball 托管回收则由逻辑侧统一调用 recycle）
signal pool_finished(node: Node)

@onready var smoke_particles: GPUParticles2D = $SmokeParticles
@onready var explosion_smoke: GPUParticles2D = $ExplosionSmoke
@onready var fireball_body: ColorRect = $FireballBody
@onready var spark_particles: GPUParticles2D = $SparkParticles
@onready var explosion_sparks: GPUParticles2D = $ExplosionSparks
@onready var explosion_streaks: GPUParticles2D = $ExplosionStreaks

var _shader_mat: ShaderMaterial


func _ready() -> void:
	# 独立拷贝材质，避免同时发射多个火球时共享参数串台
	if fireball_body.material is ShaderMaterial:
		_shader_mat = fireball_body.material.duplicate() as ShaderMaterial
		fireball_body.material = _shader_mat
	else:
		push_warning("GreatFireballVisual: FireballBody 未挂载 ShaderMaterial。")


## 对象池出池激活：严格按“归位缩放 -> 重置 Shader -> 恢复显示/处理 -> restart() 粒子”顺序执行
func activate_from_pool(data: Dictionary) -> void:
	# 1. 先归位与重置旋转/缩放，防止 local_coords = false 的粒子从上次爆炸点拉丝
	if data.has("position"):
		global_position = data["position"] as Vector2
	if data.has("rotation"):
		rotation = float(data["rotation"])
	scale = Vector2.ONE
	explosion_smoke.rotation = 0.0
	explosion_sparks.rotation = 0.0
	explosion_streaks.rotation = 0.0

	# 2. 重置所有动态 Shader uniform（含白闪与 64 向遮挡开关）
	var init_nozzle_x: float = float(data.get("nozzle_x", -10.0))
	_set_shader_param(&"launch_progress", 0.0)
	_set_shader_param(&"nozzle_x", init_nozzle_x)
	_set_shader_param(&"jet_presence", 1.0)
	_set_shader_param(&"explode_progress", 0.0)
	_set_shader_param(&"flash_amount", 0.0)
	_set_shader_param(&"use_occlusion", 0.0)
	fireball_body.visible = true

	# 3. 恢复可见性与处理模式
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT

	# 4. 清空旧爆炸粒子缓冲，并在新发射点 restart() 尾迹粒子
	explosion_sparks.restart()
	explosion_sparks.emitting = false
	explosion_streaks.restart()
	explosion_streaks.emitting = false
	explosion_smoke.restart()
	explosion_smoke.emitting = false

	spark_particles.amount_ratio = 0.35
	smoke_particles.amount_ratio = 0.35
	spark_particles.restart()
	spark_particles.emitting = true
	smoke_particles.restart()
	smoke_particles.emitting = true


## 对象池入池休眠
func deactivate_to_pool() -> void:
	spark_particles.emitting = false
	smoke_particles.emitting = false
	explosion_sparks.emitting = false
	explosion_streaks.emitting = false
	explosion_smoke.emitting = false

	fireball_body.visible = false
	_set_shader_param(&"flash_amount", 0.0)
	_set_shader_param(&"explode_progress", 0.0)
	_set_shader_param(&"use_occlusion", 0.0)

	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func reset_for_launch(initial_nozzle_x: float = -10.0) -> void:
	activate_from_pool({
		"position": global_position,
		"rotation": rotation,
		"nozzle_x": initial_nozzle_x,
	})


func update_launch(ease_t: float, local_nozzle_x: float, jet_pres: float = 1.0) -> void:
	_set_shader_param(&"launch_progress", ease_t)
	_set_shader_param(&"nozzle_x", local_nozzle_x)
	_set_shader_param(&"jet_presence", jet_pres)
	spark_particles.amount_ratio = lerpf(0.35, 1.0, ease_t)
	smoke_particles.amount_ratio = lerpf(0.35, 1.0, ease_t)


func enter_flight(local_nozzle_x: float, jet_pres: float = 1.0) -> void:
	_set_shader_param(&"launch_progress", 1.0)
	_set_shader_param(&"nozzle_x", local_nozzle_x)
	_set_shader_param(&"jet_presence", jet_pres)
	spark_particles.amount_ratio = 1.0
	smoke_particles.amount_ratio = 1.0


func update_flight_tail(jet_pres: float, local_nozzle_x: float) -> void:
	_set_shader_param(&"jet_presence", jet_pres)
	_set_shader_param(&"nozzle_x", local_nozzle_x)


func trigger_explosion(impact_normal: Vector2 = Vector2.ZERO, occlusion_dists: PackedFloat32Array = PackedFloat32Array()) -> void:
	# 停止尾迹发射，原地保留已生成的烟雾与火星自然消散
	spark_particles.emitting = false
	smoke_particles.emitting = false

	# 应用 64 向世界射线遮挡表
	if occlusion_dists.size() == 64:
		_set_shader_param(&"use_occlusion", 1.0)
		_set_shader_param(&"occlusion_dists", occlusion_dists)
	else:
		_set_shader_param(&"use_occlusion", 0.0)

	# 将半球爆炸粒子朝向撞击法线，避免粒子穿到墙后或地下
	if impact_normal.length_squared() > 0.01:
		var n_angle: float = impact_normal.angle()
		explosion_smoke.rotation = n_angle
		explosion_sparks.rotation = n_angle
		explosion_streaks.rotation = n_angle

	# 触发半球飞溅的火星、高速放射状火线和重型黑烟
	explosion_sparks.restart()
	explosion_sparks.emitting = true
	explosion_streaks.restart()
	explosion_streaks.emitting = true
	explosion_smoke.restart()
	explosion_smoke.emitting = true

	# 首帧立即打满星芒白光闪烁
	_set_shader_param(&"flash_amount", 1.0)
	_set_shader_param(&"explode_progress", 0.01)


func update_explosion(exp_t: float, is_flashing: bool) -> void:
	_set_shader_param(&"flash_amount", 1.0 if is_flashing else 0.0)
	_set_shader_param(&"explode_progress", exp_t)
	if exp_t >= 1.0:
		fireball_body.visible = false


## 未发生碰撞、飞出远端后的静默收尾（不触发任何爆炸效果）
func stop_silently() -> float:
	fireball_body.visible = false
	spark_particles.emitting = false
	smoke_particles.emitting = false
	return maxf(spark_particles.lifetime, smoke_particles.lifetime)


func get_max_explosion_particle_lifetime() -> float:
	return maxf(explosion_sparks.lifetime, maxf(explosion_smoke.lifetime, explosion_streaks.lifetime))


func _set_shader_param(param: StringName, value: Variant) -> void:
	if _shader_mat:
		_shader_mat.set_shader_parameter(param, value)
