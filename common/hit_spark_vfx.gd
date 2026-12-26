class_name HitSparkVFX
extends GPUParticles2D

## 通用一次性像素粒子特效模板（可直接接入 VFXPool 对象池）
## 使用方式：将本脚本挂到 One-Shot 的 GPUParticles2D 场景根节点，
## 通过 VFXPool.spawn_visual(scene, world_pos, rot) 调用即可自动播放并回收。
signal pool_finished(node: Node)

## 粒子生命周期结束后额外预留的回收缓冲时长（秒）
@export var extra_tail_margin: float = 0.05

var _recycle_timer: float = 0.0
var _active: bool = false


func activate_from_pool(data: Dictionary) -> void:
	# 1. 先归位与重置缩放，避免 world-space 粒子从旧位置拉丝
	if data.has("position"):
		global_position = data["position"] as Vector2
	if data.has("rotation"):
		rotation = float(data["rotation"])
	scale = Vector2.ONE

	# 2. 恢复可见性与节点运行
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT

	# 3. 强制重置粒子缓冲并在新位置发射
	one_shot = true
	restart()
	emitting = true

	# 4. 使用浮点倒计时等待播放完毕，避免 await create_timer 协程悬空
	var safe_speed: float = maxf(speed_scale, 0.001)
	_recycle_timer = (lifetime / safe_speed) + extra_tail_margin
	_active = true


func deactivate_to_pool() -> void:
	_active = false
	_recycle_timer = 0.0
	emitting = false
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	if not _active:
		return
	_recycle_timer -= delta
	if _recycle_timer <= 0.0:
		_active = false
		pool_finished.emit(self)
