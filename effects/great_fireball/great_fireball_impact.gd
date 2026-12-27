class_name GreatFireballImpact
extends RefCounted

## 豪火球辅助工具：碰撞排除、表面法线探测、64 向遮挡采样、调色板色阶采样与确定性火星生成


static func build_exclude_rids(projectile: CollisionObject2D, caster: Node) -> Array[RID]:
	var exclude: Array[RID] = []
	if is_instance_valid(projectile):
		exclude.append(projectile.get_rid())
	if is_instance_valid(caster) and caster is CollisionObject2D:
		exclude.append((caster as CollisionObject2D).get_rid())
	return exclude


## 用短距射线获取精确撞击点与表面法线，把爆炸中心退回墙面/地面外侧 2.5px
static func probe_impact_surface(
	space_state: PhysicsDirectSpaceState2D,
	pos: Vector2,
	dir: Vector2,
	flight_radius: float,
	exclude: Array[RID],
	hit_target: Node = null
) -> Dictionary:
	var probe_forward: float = (flight_radius + 14.0) if (hit_target == null or hit_target is PhysicsBody2D) else (flight_radius * 0.45 + 4.0)
	var start_pos: Vector2 = pos - dir * (flight_radius + 6.0)
	var end_pos: Vector2 = pos + dir * probe_forward
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(start_pos, end_pos, 1, exclude)
	var hit: Dictionary = space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_normal: Vector2 = (hit["normal"] as Vector2).normalized()
		var hit_pos: Vector2 = (hit["position"] as Vector2) + hit_normal * 2.5
		return { "position": hit_pos, "normal": hit_normal, "hit_world": true }
	return { "position": pos, "normal": -dir, "hit_world": false }


## 爆炸首帧发射多条世界坐标短射线，生成归一化极坐标遮挡距离表传给 Shader
static func sample_explosion_occlusion(
	space_state: PhysicsDirectSpaceState2D,
	center: Vector2,
	exclude: Array[RID],
	max_radius: float,
	ray_count: int,
	has_ground_plane: bool = false,
	ground_y: float = 0.0
) -> PackedFloat32Array:
	var dists: PackedFloat32Array = PackedFloat32Array()
	dists.resize(ray_count)
	var safe_max: float = maxf(max_radius, 0.001)
	var ground_s: float = VfxSpace.GROUND_Y_SCALE
	var h_above: float = maxf(0.0, ground_y - center.y)
	for i in range(ray_count):
		var angle: float = -PI + (float(i) + 0.5) / float(ray_count) * TAU
		var ray_dir: Vector2 = Vector2.from_angle(angle)
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			center,
			center + ray_dir * max_radius,
			1,
			exclude
		)
		var hit: Dictionary = space_state.intersect_ray(query)
		var dist_norm: float = 1.0
		if not hit.is_empty():
			var d: float = center.distance_to(hit["position"] as Vector2) + 1.5
			dist_norm = clampf(d / safe_max, 0.0, 1.0)
		if has_ground_plane and ray_dir.y > 0.001:
			var ell_norm: float = ground_s / sqrt(maxf(ground_s * ground_s * ray_dir.x * ray_dir.x + ray_dir.y * ray_dir.y, 0.0001))
			var ground_norm: float = clampf(ell_norm + (h_above / safe_max) * ray_dir.y, 0.08, 1.0)
			dist_norm = minf(dist_norm, ground_norm)
		dists[i] = dist_norm
	return dists


## 从 VfxPalette.color_ramp 按暗到亮等距采样 band_count 个离散色阶（零硬编码元素 RGB）
static func sample_palette_bands(palette: VfxPalette, band_count: int = 5) -> PackedColorArray:
	var out: PackedColorArray = PackedColorArray()
	var safe_count: int = maxi(band_count, 2)
	if palette != null and palette.color_ramp != null and palette.color_ramp.gradient != null:
		var grad: Gradient = palette.color_ramp.gradient
		if not grad.colors.is_empty():
			for i in range(safe_count):
				var u: float = (float(i) + 0.5) / float(safe_count)
				out.append(grad.sample(u))
			return out
	for _i in range(safe_count):
		out.append(Color.WHITE)
	return out


## 按标准 VFXPool params 优先级解析 VfxPalette 资源
static func resolve_palette_from_params(data: Dictionary, fallback: VfxPalette) -> VfxPalette:
	if data.has("palette") and data["palette"] is VfxPalette:
		var pal: VfxPalette = data["palette"] as VfxPalette
		if pal != null:
			return pal
	if data.has("palette_preset"):
		var preset_name: String = String(data["palette_preset"])
		if VFXPalettes.has_preset(preset_name):
			return VFXPalettes.to_vfx_palette(preset_name)
	if data.has("palette") and (data["palette"] is PackedColorArray or data["palette"] is Array):
		var ramp: PackedColorArray = VFXPalettes.resolve_from_params(data, "")
		if not ramp.is_empty():
			return _wrap_ramp_as_palette(ramp, fallback)
	return fallback


## 代码兜底默认时序（与 great_fireball_timing.tres 保持一致）
static func build_default_timing() -> VFXTiming:
	var t: VFXTiming = VFXTiming.new()
	t.windup = 0.20
	t.duration = 0.52
	t.recovery = 0.45
	t.loop = false
	t.fps = 16
	var cast_cue: VFXHitCue = VFXTiming.create_cue(0.0, 0.0, 0.0, 0.0, &"cast", 0.0, &"")
	var impact_cue: VFXHitCue = VFXTiming.create_cue(0.20, 0.045, 6.5, 0.24, &"impact", 1.6, &"char")
	t.hits = [cast_cue, impact_cue]
	return t


## 确定性扇形生成独立物理火星/水珠（全部随机流严格来自传入的 rng 与 base_seed）
static func spawn_forging_sparks(
	host: Node, impact_pos: Vector2, impact_normal: Vector2, rng: RandomNumberGenerator,
	base_seed: int, min_count: int, max_count: int, speed_min: float, speed_max: float,
	palette: VfxPalette, light_scale: float, speed_scale: float, is_pooled: bool,
	vfx_layer: PixelVFXLayer, spark_scene: PackedScene, spark_visual_scene: PackedScene,
	has_ground_plane: bool = false, base_ground_y: float = 0.0
) -> void:
	if not is_instance_valid(host) or spark_scene == null or spark_visual_scene == null:
		return

	var count: int = rng.randi_range(min_count, max_count)
	var base_angle: float = impact_normal.angle()
	var is_side_wall: bool = absf(impact_normal.y) < 0.4
	var spread_half: float = deg_to_rad(72.0)
	var step: float = (spread_half * 2.0) / float(maxi(count, 1))

	for i in range(count):
		var jitter: Vector2 = Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-3.0, 3.0))
		var spawn_pos: Vector2 = impact_pos + impact_normal * 1.5 + jitter
		var rel_angle: float = -spread_half + step * (float(i) + 0.5) + rng.randf_range(-0.14, 0.14)
		var dir: Vector2 = Vector2.from_angle(base_angle + rel_angle)
		if is_side_wall and dir.y > 0.0:
			dir = Vector2(dir.x, -absf(dir.y) * 0.55).normalized()

		var speed: float = rng.randf_range(speed_min, speed_max)
		var life: float = rng.randf_range(0.85, 1.35)
		var child_seed: int = VFXSeed.derive(base_seed, StringName("spark_%d" % i))
		var spark_gy: float = base_ground_y + rng.randf_range(-8.0, 14.0) * VfxSpace.GROUND_Y_SCALE

		if is_pooled:
			var spark_data: Dictionary = {
				"velocity": dir * speed, "lifetime": life, "vfx_layer": vfx_layer,
				"palette": palette, "seed": child_seed, "light_scale": light_scale, "speed_scale": speed_scale,
			}
			if has_ground_plane:
				spark_data["ground_y"] = spark_gy
			VFXPool.spawn_paired(spark_scene, spark_visual_scene, spawn_pos, dir, spark_data)
		else:
			var spark: ForgingSpark = spark_scene.instantiate() as ForgingSpark
			host.add_child(spark)
			spark.global_position = spawn_pos
			spark.apply_palette(palette)
			spark.launch(dir * speed, vfx_layer, life, child_seed, light_scale, speed_scale, has_ground_plane, spark_gy)


static func _wrap_ramp_as_palette(ramp: PackedColorArray, fallback: VfxPalette) -> VfxPalette:
	var pal: VfxPalette = VfxPalette.new()
	var ramp_tex: GradientTexture1D = GradientTexture1D.new()
	ramp_tex.width = 64
	ramp_tex.gradient = VFXPalettes.to_gradient(ramp, false)
	pal.color_ramp = ramp_tex
	pal.particle_gradient = VFXPalettes.to_gradient(ramp, true)
	var light_idx: int = clampi(int(roundf(float(ramp.size() - 1) * 0.75)), 0, ramp.size() - 1)
	pal.light_color = ramp[light_idx]
	if fallback != null:
		pal.light_energy = fallback.light_energy
		pal.glow_intensity = fallback.glow_intensity
		pal.override_particle_gravity = fallback.override_particle_gravity
		pal.particle_gravity_y = fallback.particle_gravity_y
		pal.override_noise_turbulence = fallback.override_noise_turbulence
		pal.noise_turbulence = fallback.noise_turbulence
	return pal
