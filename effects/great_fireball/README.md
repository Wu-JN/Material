# great_fireball — 豪火球之术（像素风程序化特效）

基于 **Godot 4.8** 的零外部贴图「豪火球之术」像素特效，采用**逻辑与表现分离**架构接入公共 `PixelVFXLayer` 与 `VFXPool` 对象池，在 `canvas_items` 拉伸模式（含 `Stretch Aspect = expand` 宽屏）下任意角度飞行均无斜像素（Mixels）。

## 视觉阶段与特性

1. **发射阶段（`0.0s ~ 0.20s`）**：从嘴部喷出细长高压火流并迅速膨胀出流线型火球头部，喷口位置在发射期锁死施法点。
2. **收束脱离（`0.20s ~ 0.29s`）**：喷口火流在 `0.09s` 内迅速收束断离，此后飞行态**零残留嘴部尖刺**。
3. **流线型飞行阶段**：各向异性滑流噪声驱动的 C1 连续椭圆/水滴流线造型（迎风鼻尖高温紧致无黑烟，尾流平滑收尖并拉出分叉火丝），搭配收窄的滑流火星与尾流黑烟。
   - **未碰撞不爆炸**：若未碰到任何物体，会保持流线型正常飞出屏幕；静默回收距离动态适配宽屏（`maxf(max_flight_distance, get_viewport_rect().size.x + 160.0)`），超过距离或 `max_lifetime`（`5.0s`）后静默收尾回收。
4. **碰撞爆裂阶段（含 64 向世界射线遮挡）**：仅在 `body_entered` / `area_entered` 命中物体时触发：
   - **精确表面探测与贴合**：短距射线探测真实撞击点与表面法线，将爆炸中心退回表面外侧 `2.5px` 并归零旋转，使 Shader 极坐标与世界射线角度 `1:1` 对齐；
   - **64 向极坐标世界遮挡**：爆炸首帧沿 `64` 个方向发射短距世界射线（检测 `Layer 1 = World`），生成 `occlusion_dists[64]` 传入 Shader（`use_occlusion = 1.0`），火焰冲击环与爆芯会被墙体/地面真实截断，不穿墙；
   - 星芒白黄闪光（`#FFF7D6`）与强阶梯 `PointLight2D` 照亮周围墙面和地面；
   - `176x128` 画布双层爆裂（外层高速超音速激波环 + 内部厚重翻滚爆芯），爆炸烟雾/火星/高速火线全部沿撞击法线朝开放半球喷射；
   - 延迟生成 **4~6 颗独立物理「打铁」火星（`ForgingSpark`）**：沿撞击法线 `±72°` 扇形分层迸溅（撞侧墙时轻微上扬），带真实重力、空气阻力、墙面/地面弹性反弹、`0.24s` 长线性拖尾（白黄 → 亮黄 → 炽橙 → 断续暗红尾尖）、V 字反弹折线与 `5x5` `+` 十字反弹闪光。

## 5 色阶硬切换配色

| 层次 | 色值 | 说明 |
| :--- | :--- | :--- |
| 核心白黄 | `#FFF7D6` | 鼻尖高温、爆闪星芒、火星火头与近头拖尾 |
| 亮黄 | `#FFCC33` | 内层主体火焰、火星中段拖尾、反弹星芒 |
| 炽橙 | `#FF661A` | 中外层滑流火焰、火星冷却拖尾 |
| 暗红 | `#B31B1B` | 尾流边缘、断续火星尾尖 |
| 黑烟 | `#2B1B1E` | 尾流烟雾、爆炸残留浓烟 |

## 文件清单

| 文件 | 是否需要移植 | 说明 |
| :--- | :--- | :--- |
| `great_fireball.tscn` / `.gd` | **是** | 主世界逻辑节点（`Area2D` 碰撞、64 向遮挡采样、`PointLight2D`、`RemoteTransform2D`、对象池协议与火星生成） |
| `great_fireball_visual.tscn` / `.gd` | **是** | 离屏纯视觉节点（`176x128` `ColorRect` + 尾迹/半球爆炸 `GPUParticles2D`，严格防拉丝激活顺序） |
| `great_fireball.gdshader` | **是** | 零外部贴图程序化噪声火焰、爆裂与 64 向极坐标遮挡 Shader（`16 FPS` 抽帧、`Nearest`） |
| `forging_spark.tscn` / `.gd` | **是** | 独立物理火星（`CharacterBody2D` 弹跳 + 微型 `PointLight2D` + 对象池协议） |
| `forging_spark_visual.tscn` / `.gd` | **是** | 长线性像素拖尾与反弹闪光绘制节点 |
| `demo_stage.tscn` / `.gd` | 否（仅预览） | 独立测试舞台（暗色环境、施法者剪影、可开关石墙、震屏、`VFXPool` 预热与调用示范） |

## 依赖关系
- **目录内部**：`.gd` 脚本全部使用相对路径 `preload("./...")`，`.tscn` 均带 `uid://` 引用，可直接将本目录放到新项目任意子路径下。
- **公共依赖**：依赖 `res://common/`（`PixelVFXLayer` 与 Autoload `VFXPool`）。
  - 正式场景通过 `VFXPool.spawn_paired(...)` 复用池化实例；
  - 单独按 `F6` 打开 `great_fireball.tscn` 预览时，若无 `PixelVFXLayer` 或未受 `VFXPool` 管理（`_pool_managed = false`），会自动触发 `auto_launch` 并回退为非池化本地子节点模式。

## 调用示例

### 推荐：接入 `VFXPool` 对象池（零 GC / 连发防拉丝）
```gdscript
const FIREBALL_SCENE := preload("./great_fireball.tscn")
const FIREBALL_VISUAL_SCENE := preload("./great_fireball_visual.tscn")
const FORGING_SPARK_SCENE := preload("./forging_spark.tscn")
const FORGING_SPARK_VISUAL_SCENE := preload("./forging_spark_visual.tscn")

func _ready() -> void:
	# PixelVFXLayer._ready() 已自动注册 vfx_root；此处注册主世界逻辑容器并预热
	VFXPool.register_world_root(self)
	VFXPool.prewarm(FIREBALL_SCENE, 4, false)
	VFXPool.prewarm(FIREBALL_VISUAL_SCENE, 4, true)
	VFXPool.prewarm(FORGING_SPARK_SCENE, 16, false)
	VFXPool.prewarm(FORGING_SPARK_VISUAL_SCENE, 16, true)

func cast_fireball(dir: Vector2) -> GreatFireball:
	var fb: GreatFireball = VFXPool.spawn_paired(
		FIREBALL_SCENE,
		FIREBALL_VISUAL_SCENE,
		$MouthMarker.global_position,
		dir,
		{
			"caster": self,
			"vfx_layer": $PixelVFXLayer,
		}
	) as GreatFireball
	# 复用节点务必先判重，避免重复连接信号
	if is_instance_valid(fb) and not fb.exploded.is_connected(_on_fireball_exploded):
		fb.exploded.connect(_on_fireball_exploded)
	return fb
```

### 备选：独立非池化一次性调用
```gdscript
var fb := FIREBALL_SCENE.instantiate() as GreatFireball
fb.auto_launch = false
get_tree().current_scene.add_child(fb)
fb.global_position = $MouthMarker.global_position
fb.exploded.connect(_on_fireball_exploded)
fb.launch(dir, self, $PixelVFXLayer) # vfx_layer 可传 null，自动按组查找
```

## 常用可调参数（Inspector）

- **`GreatFireball`**：
  - 时间轴：`launch_duration`（`0.20`）、`detach_duration`（`0.09`）、`explode_duration`（`0.52`）、`flash_duration`（`0.055`）、`max_lifetime`（`5.0`）
  - 运动与碰撞：`launch_expand_speed`（`210.0`）、`flight_speed`（`235.0`）、`launch_radius`（`6.0`）、`flight_radius`（`16.0`）、`max_flight_distance`（`960.0`）、`retracted_nozzle_x`（`-14.0`）、`auto_launch`（`true`，池化预热时自动跳过）
  - 打铁火星：`min_forging_sparks`（`4`）、`max_forging_sparks`（`6`）、`forging_spark_speed_min`（`175.0`）、`forging_spark_speed_max`（`315.0`）
  - 光照闪烁：`light_flicker_fps`（`16.0`）、`base_light_energy`（`1.45`）、`impact_light_energy`（`4.20`）、`base_light_scale`（`1.90`）
- **`ForgingSparkVisual`**：
  - `trail_duration`（`0.24`）：调大拖尾更长，调小更短促；`max_trail_points`（`28`）。
- **`ForgingSpark`**：
  - `gravity`（`430.0`）、`air_drag`（`0.55`）、`bounce_restitution`（`0.58`）、`bounce_tangent_friction`（`0.82`）、`lifetime`（`1.0`）、`base_light_energy`（`0.70`）。

## 移植时的碰撞层检查清单
本素材默认物理层约定为：`Layer 1 = World（地形/墙壁）`、`Layer 2 = Projectile（火球）`、`Layer 3 = Enemy（敌人）`。
- `GreatFireball`：`collision_layer = 2`，`collision_mask = 5`（World + Enemy）；爆炸表面探测与 **64 向遮挡射线**固定查询 `Layer 1 = World`。
- `ForgingSpark`：`collision_layer = 0`，`collision_mask = 1`（仅 World）。

复制到新项目后，请根据新项目的层设置重新勾选上述两个节点的 `Collision Layer / Mask`。

## 预览操作（`demo_stage.tscn`）
- **`F5`**：启动演示场景（自动预热对象池并向右发射 1 发测试）。
- **`Space`**：向右水平发射。
- **鼠标左键**：朝光标方向任意角度发射（可验证斜向无 Mixels 与连发复用无拉丝）。
- **`W`**：开关石墙（开启时验证撞墙 64 向遮挡爆裂与火星弹跳；关闭时验证无碰撞持续飞出屏幕）。
