class_name VFXHitCue
extends Resource

## 单次命中/爆发打击感锚点数据（用于对齐特效帧、顿帧、震屏与测试靶标反馈）

@export var time: float = 0.0
@export var freeze_duration: float = 0.0
@export var freeze_time_scale: float = 0.04
@export var shake_intensity: float = 0.0
@export var shake_duration: float = 0.0
@export var push: float = 1.2
@export var skin: StringName = &""
@export var tag: StringName = &"hit"


## 导出为纯字典（便于调试打印或跨模块序列化）
func to_dict() -> Dictionary:
	return {
		"time": time,
		"freeze_duration": freeze_duration,
		"freeze_time_scale": freeze_time_scale,
		"shake_intensity": shake_intensity,
		"shake_duration": shake_duration,
		"push": push,
		"skin": skin,
		"tag": tag,
	}
