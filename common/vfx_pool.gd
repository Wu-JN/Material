extends Node

## 全局泛型像素特效对象池（Autoload 单例：VFXPool）
## 按 PackedScene 分桶管理，支持鸭子类型入池协议：
## - signal pool_finished(node: Node)   （可选：节点播放完毕后自动触发回收）
## - func activate_from_pool(data: Dictionary) -> void （可选：出池激活）
## - func deactivate_to_pool() -> void （可选：入池休眠）
## - func apply_palette(palette: VfxPalette) -> void （可选：数据驱动换肤；传 null 复原默认配色）
##
## 标准出池 params 约定键（按需消费，鸭子类型零强耦合）：
## - seed: int / take: int              （确定性随机种子与变体偏移，配合 VFXSeed）
## - palette: VfxPalette / PackedColorArray（推荐传 VfxPalette 资源；兼容 PackedColorArray 与 palette_preset: String）
## - light_scale: float                 （Light 层与光源强度倍率，默认 1.0）
## - flip: bool                         （水平镜像）
## - speed_scale: float                 （播放倍速，0.0 可供宿主独立顿帧）
## - target_parent: Node                （覆盖默认 _vfx_root，支持双层 PixelVFXLayer 前后景路由）
##
## 离线 BAKED 预留位约定（高频小尺寸反馈特效，未来接入零池代码改动）：
## - Node2D 包裹 ColorSprite: AnimatedSprite2D + 可选 LightSprite: AnimatedSprite2D (pixel_light.gdshader)
## - 加载预烘焙 .res SpriteFrames，显式 centered=false / offset=-pivot / TEXTURE_FILTER_NEAREST
## - 实现 pool_finished / activate_from_pool / deactivate_to_pool 即可直接 spawn_visual()

const META_SCENE := &"_pool_scene"
const META_IN_POOL := &"_in_pool"
const META_MANAGED := &"_pool_managed"

## 分桶池：{ PackedScene: Array[Node] }
var _pools: Dictionary = {}

var _vfx_root: Node = null
var _world_root: Node = null
var _vfx_root_exit_cb: Callable = Callable()
var _world_root_exit_cb: Callable = Callable()


## 注册防斜像素层视觉容器（通常在 PixelVFXLayer._ready() 中调用）
func register_vfx_root(vfx_root: Node) -> void:
	if _vfx_root == vfx_root:
		return
	if is_instance_valid(_vfx_root) and _vfx_root_exit_cb.is_valid() and _vfx_root.tree_exiting.is_connected(_vfx_root_exit_cb):
		_vfx_root.tree_exiting.disconnect(_vfx_root_exit_cb)

	_vfx_root = vfx_root
	if is_instance_valid(_vfx_root):
		_vfx_root_exit_cb = _on_registered_root_exiting.bind(_vfx_root, true)
		if not _vfx_root.tree_exiting.is_connected(_vfx_root_exit_cb):
			_vfx_root.tree_exiting.connect(_vfx_root_exit_cb, CONNECT_ONE_SHOT)


## 注册主世界逻辑容器（通常在关卡根节点的 _ready() 中调用）
func register_world_root(world_root: Node) -> void:
	if _world_root == world_root:
		return
	if is_instance_valid(_world_root) and _world_root_exit_cb.is_valid() and _world_root.tree_exiting.is_connected(_world_root_exit_cb):
		_world_root.tree_exiting.disconnect(_world_root_exit_cb)

	_world_root = world_root
	if is_instance_valid(_world_root):
		_world_root_exit_cb = _on_registered_root_exiting.bind(_world_root, false)
		if not _world_root.tree_exiting.is_connected(_world_root_exit_cb):
			_world_root.tree_exiting.connect(_world_root_exit_cb, CONNECT_ONE_SHOT)


## 预热指定场景的对象池
func prewarm(scene: PackedScene, count: int, is_visual: bool = true) -> void:
	if scene == null or count <= 0:
		return
	var target_parent: Node = _resolve_parent(is_visual)
	if not is_instance_valid(target_parent):
		push_warning("VFXPool.prewarm: 未找到可用容器（请先注册 vfx_root 或 world_root）。")
		return

	var bucket: Array = _get_or_create_bucket(scene)
	for _i in range(count):
		var node: Node = _create_dormant_instance(scene, target_parent)
		bucket.append(node)


## 生成纯视觉特效（优先放入 params["target_parent"] 或默认 vfx_root）
func spawn_visual(scene: PackedScene, pos: Vector2, rot: float = 0.0, params: Dictionary = {}) -> Node:
	if scene == null:
		return null
	var target_parent: Node = _resolve_spawn_parent(params, true)
	if not is_instance_valid(target_parent):
		push_warning("VFXPool.spawn_visual: 未找到可用视觉容器。")
		return null

	var node: Node = _acquire(scene, target_parent)
	var data: Dictionary = params.duplicate()
	data["position"] = pos
	data["rotation"] = rot
	_activate_node(node, data)
	return node


## 生成逻辑+视觉分离的配对特效（逻辑放主世界 world_root，视觉放 params["target_parent"] 或默认 vfx_root）
func spawn_paired(logic_scene: PackedScene, visual_scene: PackedScene, pos: Vector2, dir: Vector2, params: Dictionary = {}) -> Node:
	if logic_scene == null:
		return null
	var world_parent: Node = _resolve_parent(false)
	var visual_parent: Node = _resolve_spawn_parent(params, true)
	if not is_instance_valid(world_parent):
		push_warning("VFXPool.spawn_paired: 未找到可用主世界容器。")
		return null

	var norm_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.0 else Vector2.RIGHT
	var visual: Node = null
	if visual_scene != null and is_instance_valid(visual_parent):
		# 先出池但保持休眠，交给逻辑节点归位并统一唤醒，避免先跳变再归位导致粒子拉丝
		visual = _acquire(visual_scene, visual_parent)

	var logic: Node = _acquire(logic_scene, world_parent)
	var data: Dictionary = params.duplicate()
	data["position"] = pos
	data["direction"] = norm_dir
	data["rotation"] = norm_dir.angle()
	if is_instance_valid(visual):
		data["visual"] = visual

	_activate_node(logic, data)

	# 兜底：若未来扩展的简单配对特效没有在 logic.activate_from_pool 内手动激活 visual，则自动唤醒
	if is_instance_valid(visual) and visual.process_mode == Node.PROCESS_MODE_DISABLED:
		var visual_data: Dictionary = params.duplicate()
		visual_data["position"] = pos
		visual_data["direction"] = norm_dir
		visual_data["rotation"] = norm_dir.angle()
		_activate_node(visual, visual_data)

	return logic


## 归还节点到对象池（幂等保护，防止同帧重复入池）
func recycle(node: Node) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if node.get_meta(META_IN_POOL, false):
		return

	if not node.get_meta(META_MANAGED, false):
		node.queue_free()
		return

	var scene: PackedScene = node.get_meta(META_SCENE, null) as PackedScene
	if scene == null:
		node.queue_free()
		return

	# 先打标再调用回调，防止 deactivate_to_pool 内部重入造成重复入池
	node.set_meta(META_IN_POOL, true)

	if node.has_method(&"deactivate_to_pool"):
		node.call(&"deactivate_to_pool")

	if node is CanvasItem:
		(node as CanvasItem).visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED

	var bucket: Array = _get_or_create_bucket(scene)
	bucket.append(node)


## 查询某场景当前处于池中休眠状态的可用实例数量（便于调试与验证）
func get_pool_count(scene: PackedScene) -> int:
	if scene == null or not _pools.has(scene):
		return 0
	var bucket: Array = _pools[scene] as Array
	var valid_count: int = 0
	for item in bucket:
		var n: Node = item as Node
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			valid_count += 1
	return valid_count


func _resolve_spawn_parent(params: Dictionary, is_visual: bool) -> Node:
	if params.has("target_parent"):
		var override_parent: Node = params["target_parent"] as Node
		if is_instance_valid(override_parent):
			return override_parent
	return _resolve_parent(is_visual)


func _resolve_parent(is_visual: bool) -> Node:
	if is_visual:
		if is_instance_valid(_vfx_root):
			return _vfx_root
		if is_instance_valid(_world_root):
			return _world_root
		return get_tree().current_scene if get_tree() != null else null
	if is_instance_valid(_world_root):
		return _world_root
	return get_tree().current_scene if get_tree() != null else null


func _get_or_create_bucket(scene: PackedScene) -> Array:
	if not _pools.has(scene):
		var new_bucket: Array = []
		_pools[scene] = new_bucket
		return new_bucket
	return _pools[scene] as Array


func _acquire(scene: PackedScene, target_parent: Node) -> Node:
	var bucket: Array = _get_or_create_bucket(scene)
	# 从后向前扫描：仅剔除失效节点，保留挂在其他仍存活父节点（如双层 PixelVFXLayer 副层）上的休眠实例
	for i in range(bucket.size() - 1, -1, -1):
		var candidate: Node = bucket[i] as Node
		if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			bucket.remove_at(i)
			continue
		if candidate.get_parent() == target_parent:
			bucket.remove_at(i)
			candidate.set_meta(META_IN_POOL, false)
			return candidate

	var created: Node = _create_dormant_instance(scene, target_parent)
	created.set_meta(META_IN_POOL, false)
	return created


func _create_dormant_instance(scene: PackedScene, target_parent: Node) -> Node:
	var node: Node = scene.instantiate()
	node.set_meta(META_SCENE, scene)
	node.set_meta(META_MANAGED, true)
	node.set_meta(META_IN_POOL, true)

	# add_child 之前先休眠，避免触发 _ready() 中的 auto_launch 或多余首帧渲染
	if node is CanvasItem:
		(node as CanvasItem).visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED

	target_parent.add_child(node)

	if node.has_signal(&"pool_finished"):
		var cb: Callable = Callable(self, "recycle")
		if not node.is_connected(&"pool_finished", cb):
			node.connect(&"pool_finished", cb)

	if node.has_method(&"deactivate_to_pool"):
		node.call(&"deactivate_to_pool")

	if node is CanvasItem:
		(node as CanvasItem).visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED

	return node


func _activate_node(node: Node, data: Dictionary) -> void:
	if node.has_method(&"activate_from_pool"):
		node.call(&"activate_from_pool", data)
		return

	# 未实现协议节点的兜底激活逻辑（若实现了 apply_palette，则透传 palette 或 null 以防池复用串色）
	if node.has_method(&"apply_palette"):
		var raw_pal: Variant = data["palette"] if data.has("palette") else null
		if raw_pal == null or raw_pal is VfxPalette:
			node.call(&"apply_palette", raw_pal as VfxPalette)
	if node is Node2D:
		var n2d: Node2D = node as Node2D
		if data.has("position"):
			n2d.global_position = data["position"] as Vector2
		if data.has("rotation"):
			n2d.rotation = float(data["rotation"])
	if node is CanvasItem:
		(node as CanvasItem).visible = true
	node.process_mode = Node.PROCESS_MODE_INHERIT


func _on_registered_root_exiting(exiting_root: Node, is_vfx: bool) -> void:
	if is_vfx and _vfx_root == exiting_root:
		_vfx_root = null
		_vfx_root_exit_cb = Callable()
	elif not is_vfx and _world_root == exiting_root:
		_world_root = null
		_world_root_exit_cb = Callable()

	_purge_for_root(exiting_root)


func _purge_for_root(exiting_root: Node) -> void:
	var keys: Array = _pools.keys()
	for key in keys:
		var bucket: Array = _pools[key] as Array
		var kept: Array = []
		for item in bucket:
			var n: Node = item as Node
			if not is_instance_valid(n) or n.is_queued_for_deletion():
				continue
			if is_instance_valid(exiting_root) and (n == exiting_root or exiting_root.is_ancestor_of(n)):
				continue
			kept.append(n)
		if kept.is_empty():
			_pools.erase(key)
		else:
			_pools[key] = kept
