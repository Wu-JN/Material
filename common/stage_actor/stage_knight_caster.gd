class_name StageKnightCaster
extends Node2D

## 公共预览舞台 3D 投影骑士施法者（供 common/arena/vfx_arena.tscn 复用调试）
## 注意：仅用于预览调试，正式导出到游戏工程时随 common/arena/ 一并剔除。

signal pose_track_finished()

const GHOST_LIFE: float = 0.20

@export var facing_left: bool = false:
	set(v):
		facing_left = v
		_apply_facing()
@export var weapon: String = ""
@export var idle_breathing: bool = true
@export var ghost_color: Color = Color(0.56, 0.71, 1.0, 0.55)
@export var speed_scale: float = 1.0

@onready var body_sprite: Sprite2D = $BodySprite

var _track: Array = []
var _track_time: float = 0.0
var _track_playing: bool = false
var _track_loop: bool = false
var _idle_time: float = 0.0
var _current_pose: Dictionary = {}
var _current_joints: Dictionary = {}
var _active_track_weapon: String = ""
var _ghost_acc: float = 0.0
var _ghosts: Array[Dictionary] = []
var _ghost_mat: CanvasItemMaterial = null


func _ready() -> void:
	_ghost_mat = CanvasItemMaterial.new()
	_ghost_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	body_sprite.centered = false
	body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_facing()
	reset_to_idle()


func _process(delta: float) -> void:
	var dt: float = delta * speed_scale
	_update_ghosts(dt)

	if _track_playing and not _track.is_empty():
		_track_time += dt
		var last_key: Array = _track[_track.size() - 1] as Array
		var end_t: float = float(last_key[0])
		if _track_time >= end_t:
			if _track_loop and end_t > 0.0:
				_track_time = fmod(_track_time, end_t)
			else:
				_track_time = end_t
				_track_playing = false
				_apply_pose(KnightRigSolver.pose_at(_track, _track_time))
				pose_track_finished.emit()
				return
		var sampled: Dictionary = KnightRigSolver.pose_at(_track, _track_time)
		_apply_pose(sampled)
		if sampled.has("ghost") and bool(sampled["ghost"]):
			_ghost_acc += dt
			if _ghost_acc >= 1.0 / 30.0:
				_ghost_acc = 0.0
				_spawn_ghost()
	elif idle_breathing:
		_idle_time += dt
		var breathe: float = float(int(floorf(_idle_time * 3.0)) & 1)
		var p: Dictionary = KnightRigSolver.READY.duplicate()
		p["crouch"] = float(p["crouch"]) + breathe
		p["fy"] = float(p["fy"]) + breathe
		p["by"] = float(p["by"]) + breathe
		var idle_w: String = _active_track_weapon if not _active_track_weapon.is_empty() else weapon
		if not idle_w.is_empty():
			p["weapon"] = idle_w
		_apply_pose(p)


func _draw() -> void:
	var hw: float = 11.0
	draw_rect(Rect2(-hw, 0.0, hw * 2.0, 1.0), Color(0.0, 0.0, 0.0, 0.43))
	draw_rect(Rect2(-hw + 2.0, 1.0, (hw - 2.0) * 2.0, 1.0), Color(0.0, 0.0, 0.0, 0.43))


## 直接设置静态姿态
func set_pose(pose: Dictionary) -> void:
	_track_playing = false
	var p: Dictionary = pose.duplicate()
	if not p.has("weapon") and not weapon.is_empty():
		p["weapon"] = weapon
	_apply_pose(p)


## 播放关键帧轨道（[t, pose, how?]）；start_time 默认从第一帧开始
func play_pose_track(track: Array, start_time: float = -999.0, loop_track: bool = false) -> void:
	if track.is_empty():
		return
	_track = track
	_track_loop = loop_track
	var first_key: Array = _track[0] as Array
	var last_key: Array = _track[_track.size() - 1] as Array
	var last_pose: Dictionary = last_key[1] as Dictionary
	_active_track_weapon = String(last_pose["weapon"]) if last_pose.has("weapon") and last_pose["weapon"] != null else ""
	_track_time = float(first_key[0]) if start_time < -900.0 else start_time
	_track_playing = true
	_ghost_acc = 0.0
	_apply_pose(KnightRigSolver.pose_at(_track, _track_time))


## 播放内置动作预设（&"cast_fire" / &"cast_staff" / &"sword_slash" / &"heavy_slam" / &"idle"）
func play_preset(preset_name: StringName, windup: float = 0.25, recovery: float = 0.40) -> void:
	var track: Array = KnightRigSolver.build_preset_track(preset_name, windup, recovery)
	play_pose_track(track, -999.0, preset_name == &"idle")


## 复位到待机呼吸姿态并清除残影
func reset_to_idle() -> void:
	_track_playing = false
	_track.clear()
	_active_track_weapon = ""
	_clear_ghosts()
	var p: Dictionary = KnightRigSolver.READY.duplicate()
	if not weapon.is_empty():
		p["weapon"] = weapon
	_apply_pose(p)


## 宿主顿帧接口（0.0 立即定格）
func set_vfx_speed(new_speed: float) -> void:
	speed_scale = maxf(0.0, new_speed)


## 获取指定关节点在世界空间中的坐标（如 &"handN" / &"handF" / &"chest" / &"head"）
func get_joint_world_position(joint_name: String) -> Vector2:
	var local_pt: Vector2 = _current_joints[joint_name] as Vector2 if _current_joints.has(joint_name) else Vector2(11.0, -21.0)
	var x_val: float = -local_pt.x if facing_left else local_pt.x
	return to_global(Vector2(x_val, local_pt.y))


## 获取推荐施法出口世界坐标（前手位置）
func get_cast_origin_world() -> Vector2:
	return get_joint_world_position("handN")


func _apply_facing() -> void:
	if is_instance_valid(body_sprite):
		body_sprite.scale.x = -1.0 if facing_left else 1.0


func _apply_pose(pose: Dictionary) -> void:
	_current_pose = pose
	var data: Dictionary = KnightRigRenderer.get_pose_sprite(pose)
	body_sprite.texture = data["texture"] as ImageTexture
	body_sprite.offset = data["offset"] as Vector2
	_current_joints = data["joints"] as Dictionary
	var rx: float = float(pose["x"]) if pose.has("x") and pose["x"] != null else 0.0
	var ry: float = float(pose["y"]) if pose.has("y") and pose["y"] != null else 0.0
	body_sprite.position = Vector2(-rx if facing_left else rx, ry).round()
	_apply_facing()


func _spawn_ghost() -> void:
	if _ghosts.size() >= 6 or body_sprite.texture == null:
		return
	var sp: Sprite2D = Sprite2D.new()
	sp.texture = body_sprite.texture
	sp.centered = false
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.offset = body_sprite.offset
	sp.position = body_sprite.position
	sp.scale = body_sprite.scale
	sp.modulate = ghost_color
	sp.material = _ghost_mat
	sp.z_index = -1
	add_child(sp)
	_ghosts.append({"node": sp, "age": 0.0})


func _update_ghosts(dt: float) -> void:
	for i in range(_ghosts.size() - 1, -1, -1):
		var entry: Dictionary = _ghosts[i]
		var sp: Sprite2D = entry["node"] as Sprite2D
		var age: float = float(entry["age"]) + dt
		entry["age"] = age
		if not is_instance_valid(sp) or age >= GHOST_LIFE:
			if is_instance_valid(sp):
				sp.queue_free()
			_ghosts.remove_at(i)
		else:
			var k: float = 1.0 - age / GHOST_LIFE
			sp.modulate = Color(ghost_color.r, ghost_color.g, ghost_color.b, ghost_color.a * k)


func _clear_ghosts() -> void:
	for entry in _ghosts:
		var sp: Sprite2D = entry["node"] as Sprite2D
		if is_instance_valid(sp):
			sp.queue_free()
	_ghosts.clear()
