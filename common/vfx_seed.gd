class_name VFXSeed
extends RefCounted

## 统一确定性随机种子派生工具：保证同 seed/take 下逻辑随机流与全部 GPUParticles2D 100% 可复现。
## 支持 Light Twin 粒子通过节点元数据 &"twin_of" 共享完全相同的子种子。

const META_TWIN_OF := &"twin_of"
const MAX_SAFE_SEED := 0x7FFFFFFF


## 从标准出池参数解析基准种子（叠加 take 偏移，保底 >= 1）
static func resolve_seed(params: Dictionary, fallback_seed: int = 1) -> int:
	var base: int = fallback_seed
	if params.has("seed"):
		base = int(params["seed"])
	var take_offset: int = int(params["take"]) if params.has("take") else 0
	var combined: int = (absi(base + take_offset) % MAX_SAFE_SEED)
	return maxi(1, combined)


## 按盐值派生稳定的正整数子种子（1 .. MAX_SAFE_SEED）
static func derive(base_seed: int, salt: StringName) -> int:
	var safe_base: int = maxi(1, absi(base_seed) % MAX_SAFE_SEED)
	if salt == &"":
		return safe_base
	var mixed: int = int(hash("%d|%s" % [safe_base, String(salt)])) & MAX_SAFE_SEED
	return maxi(1, mixed)


## 创建确定性 RandomNumberGenerator 实例
static func create_rng(base_seed: int, salt: StringName = &"") -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = derive(base_seed, salt)
	return rng


## 递归锁定节点树下所有 GPUParticles2D 的固定种子（兼容 &"twin_of" 同种子光晕孪生）
static func apply_particle_seeds(root: Node, base_seed: int) -> void:
	if not is_instance_valid(root):
		return
	var safe_base: int = maxi(1, absi(base_seed) % MAX_SAFE_SEED)
	_apply_recursive(root, root, safe_base)


static func _apply_recursive(root: Node, current: Node, base_seed: int) -> void:
	if current is GPUParticles2D:
		var gp: GPUParticles2D = current as GPUParticles2D
		var salt_str: String = String(root.get_path_to(gp)) if current != root else String(gp.name)
		if gp.has_meta(META_TWIN_OF):
			var twin_ref: String = String(gp.get_meta(META_TWIN_OF))
			if not twin_ref.is_empty():
				salt_str = twin_ref
		gp.use_fixed_seed = true
		gp.seed = derive(base_seed, StringName(salt_str))

	for child in current.get_children():
		_apply_recursive(root, child, base_seed)
