class_name VFXTiming
extends Resource

## 特效 Act Timing 时序契约：声明前摇、主体时长、后摇与打击锚点，
## 供宿主角色动画、VFXStageDirector 与联系表自检工具共享唯一时间真源。

@export var windup: float = 0.0
@export var duration: float = 1.0
@export var recovery: float = 0.0
@export var loop: bool = false
@export var fps: int = 30
@export var hits: Array[VFXHitCue] = []


## 返回完整演出跨度（前摇 + 特效时长 + 后摇）
func get_total_span() -> float:
	return maxf(0.0, windup) + maxf(0.0, duration) + maxf(0.0, recovery)


## 返回按时间升序排列的打击锚点拷贝
func get_sorted_hits() -> Array[VFXHitCue]:
	var sorted: Array[VFXHitCue] = []
	for cue in hits:
		if cue != null:
			sorted.append(cue)
	sorted.sort_custom(func(a: VFXHitCue, b: VFXHitCue) -> bool: return a.time < b.time)
	return sorted


## 查询区间 (t_prev, t_curr] 内命中的全部打击锚点（当 t_prev < 0 且 t_curr >= 0 时含 time == 0.0）
func get_hits_in_window(t_prev: float, t_curr: float) -> Array[VFXHitCue]:
	var matched: Array[VFXHitCue] = []
	var include_zero: bool = t_prev < 0.0 and t_curr >= 0.0
	for cue in hits:
		if cue == null:
			continue
		if include_zero and is_zero_approx(cue.time):
			matched.append(cue)
		elif cue.time > t_prev and cue.time <= t_curr:
			matched.append(cue)
	if matched.size() > 1:
		matched.sort_custom(func(a: VFXHitCue, b: VFXHitCue) -> bool: return a.time < b.time)
	return matched


## 导出为纯字典快照
func to_dict() -> Dictionary:
	var hit_dicts: Array[Dictionary] = []
	for cue in get_sorted_hits():
		hit_dicts.append(cue.to_dict())
	return {
		"windup": windup,
		"duration": duration,
		"recovery": recovery,
		"loop": loop,
		"fps": fps,
		"total_span": get_total_span(),
		"hits": hit_dicts,
	}


## 快捷工厂：构造单条 VFXHitCue
static func create_cue(
	t: float,
	freeze_dur: float = 0.0,
	shake_amp: float = 0.0,
	shake_dur: float = 0.0,
	cue_tag: StringName = &"hit",
	hit_push: float = 1.2,
	hit_skin: StringName = &""
) -> VFXHitCue:
	var cue: VFXHitCue = VFXHitCue.new()
	cue.time = t
	cue.freeze_duration = freeze_dur
	cue.shake_intensity = shake_amp
	cue.shake_duration = shake_dur
	cue.tag = cue_tag
	cue.push = hit_push
	cue.skin = hit_skin
	return cue
