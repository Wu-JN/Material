# great_fireball — 豪火球之术（GPU 数据驱动像素特效）

基于 **Godot 4.8 Forward+** 的零外部贴图投射物/爆裂像素特效切片，采用 **逻辑与视觉分离 + Color/Soft/Light 三层渲染 + `VfxPalette` 数据驱动换肤** 架构，完整接入 `PixelVFXLayer`、`VFXPool`、`VFXTiming`、`VFXSeed` 与 `VFXStageDirector`。

通过替换单个 `VfxPalette` `.tres` 资源，即可零代码将同一套切片切换为火球（高发光上飘）、水球（低泛光圆润下落）或后续扩展的雷球、光球、毒球等元素投射物。

## 核心契约与特性

1. **时序契约（`VFXTiming` / `VFXHitCue`）**：
   - 默认资源 `./great_fireball_timing.tres`（`windup=0.20s`、`duration=0.52s`、`recovery=0.45s`、`fps=16`）。
   - 含 `&"cast"`（施法锚点）与 `&"impact"`（顿帧 `0.045s` / 整数震屏 `6.5px` / 靶标推力 `1.6`）打击锚点；通过 `hit_cue_requested` 信号对接 `VFXStageDirector`。
2. **全链路确定性种子（`VFXSeed`）**：
   - 出池参数 `seed` / `take` 统一派生：逻辑灯光闪烁 RNG、火星扇形角度/速度/寿命 RNG、物理火星反弹 RNG、Shader 相位 `seed_offset` 以及全部 8 组 `GPUParticles2D` 的 `use_fixed_seed = true`（3 组 Light Twin 经 `metadata/twin_of` 与主粒子共享完全一致的种子）。
3. **`VfxPalette` 数据驱动换肤（零硬编码 RGB）**：
   - 统一实现 `apply_palette(palette: VfxPalette)`（传 `null` 安全回退 `default_palette`，防止对象池复用串色）。
   - 动态注入 `color_ramp`（自适应 `ramp_steps` 支持任意色阶数）、`light_color`、`light_energy`、`glow_intensity`、`particle_gradient` 与元素手感覆写（`particle_gravity_y`、`noise_turbulence`）。
   - 默认使用 `res://common/palettes/palette_fire.tres`；切换至 `res://common/palettes/palette_water.tres` 时自动表现为低泛光、轮廓更平滑、尾迹/炸裂水滴与物理水珠明显向下坠落的水球质感。
4. **Color / Soft / Light 严格分层**：
   - `ColorLayer`（普通 `Mix`、`hdr_scale` 锁 `1.0`）：柔透烟雾（`common/pixel_dither.gdshader` `translucent=true`）+ 硬边主体（`great_fireball.gdshader` + 4×4 Bayer 抖动消散）+ 1-bit 硬边粒子。
   - `LightLayer`（`blend_add` / HDR）：高温核心与命中星芒闪光（`great_fireball_light.gdshader`，同步执行 64 向射线遮挡裁剪，不穿墙发光）+ 3 组同种子 Light Twin 粒子。
   - 独立物理火星 `ForgingSparkVisual` 同样拆分为 Mix 像素拖尾与 `SparkLightOverlay`（`common/pixel_light.gdshader`）Add 火头/反弹星芒。
5. **64 向极坐标世界遮挡与对象池安全**：
   - 碰撞首帧探测表面法线并退回外侧 `2.5px`，归零旋转后沿 64 个方向探测 Layer 1 墙体并裁剪 Color/Light 双层火焰。
   - 全流程零 `await`、零悬空 Tween/Timer，配合 `_activation_gen` 代数保护延迟回调，严守视觉出池 4 步防拉丝顺序。

## 文件清单

| 文件 | 是否需要移植 | 说明 |
| :--- | :--- | :--- |
| `great_fireball.tscn` / `.gd` | **是** | 主世界逻辑节点（`Area2D`、`PointLight2D`、`RemoteTransform2D`、状态机、`VFXTiming` 与入池协议） |
| `great_fireball_impact.gd` | **是** | 辅助工具类（碰撞排除、表面探测、64 向遮挡、调色板采样、确定性火星生成） |
| `great_fireball_timing.tres` | **是** | 默认 `VFXTiming` 时序与 `VFXHitCue` 锚点资源 |
| `great_fireball_visual.tscn` / `.gd` | **是** | 离屏纯视觉节点（`ColorLayer` + `LightLayer` 双层与 3 组 Light Twin 粒子） |
| `great_fireball_field.gdshaderinc` | **是** | 共享流线/爆裂 SDF 与 `noise_turbulence` 调制函数 |
| `great_fireball.gdshader` | **是** | Color 层 Shader（Mix、`anim_time`、`color_ramp`、4×4 Bayer 抖动消散、64 向遮挡） |
| `great_fireball_light.gdshader` | **是** | Light 层 Shader（`blend_add`、高温核心/激波亮边/命中闪光、64 向遮挡） |
| `forging_spark.tscn` / `.gd` | **是** | 独立物理火星/水珠（`CharacterBody2D`、元素重力联动、确定性反弹） |
| `forging_spark_visual.tscn` / `.gd` | **是** | Mix 像素拖尾 + `SparkLightOverlay` Add 高光与 `5x5` 反弹十字星芒 |
| `demo_stage.tscn` / `.gd` | 否（仅预览） | 独立测试舞台（`StageKnightCaster`、`StageTargetDummy`、`VFXStageDirector`、`Tab` 调色板热切） |

## 依赖关系
- **目录内部**：`.gd` 统一使用 `preload("./...")` 相对路径。
- **公共依赖**：依赖 `res://common/`（`VFXPool` Autoload、`PixelVFXLayer`、`VfxPalette`、`VFXPalettes`、`VFXSeed`、`VFXTiming`、`VFXHitCue`、`pixel_vfx.gdshaderinc`、`pixel_dither.gdshader`、`pixel_light.gdshader`、`VFXStageDirector`）。`common/stage_actor/` 仅用于 `demo_stage.tscn` 预览调试。

## 调用示例（接入 `VFXPool` 与无代码换肤）
```gdscript
const FIREBALL_SCENE := preload("./great_fireball.tscn")
const FIREBALL_VISUAL_SCENE := preload("./great_fireball_visual.tscn")
const WATER_PALETTE := preload("res://common/palettes/palette_water.tres")

func cast_orb(origin: Vector2, dir: Vector2, pal: VfxPalette, cast_seed: int) -> GreatFireball:
	var fb: GreatFireball = VFXPool.spawn_paired(
		FIREBALL_SCENE,
		FIREBALL_VISUAL_SCENE,
		origin,
		dir,
		{
			"caster": self,
			"vfx_layer": $PixelVFXLayer,
			"palette": pal,
			"seed": cast_seed,
		}
	) as GreatFireball
	if is_instance_valid(fb):
		$VFXStageDirector.bind_vfx_signals(fb)
	return fb
```

## 预览操作（`demo_stage.tscn`）
- **`F5`**：启动独立测试舞台（自动预热对象池并由骑士施法者发射 1 发火焰豪火球）。
- **`Tab`**：切换下一发待发射的调色板（默认在 `palette_fire.tres` ↔ `palette_water.tres` 间切换，右上角实时显示名称；已飞出的旧弹体保持原元素，支持火/水同屏共飞对比）。
- **`Space` / 鼠标左键**：发射当前调色板对应的投射物。
- **`W`**：开关稻草标靶（`Dummy: ON` ↔ `OFF`，关闭时验证无碰撞静默飞出回收）。

### 扩展后续元素（雷球、光球等）
新建继承 `VfxPalette` 的 `.tres` 资源并配置 `color_ramp`、`light_color`、`light_energy`、`glow_intensity`、`particle_gradient` 及可选重力/湍流覆盖，直接加入 `demo_stage.tscn` 的 `test_palettes` 数组即可通过 `Tab` 键直接预览，无需修改核心特效脚本或 Shader。
