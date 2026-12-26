# explosion — 爆裂魔法（Explosion）垂直切片

伪 2.5D 像素风「爆裂魔法」完整演出版特效（总时长 `5.50s`），遵循新版 Forward+ GPU 像素特效架构：
**逻辑 / `ColorLayer` / `LightLayer` / 顶层 `ScreenVFXLayer` 分离**，全面接入 `VFXTiming`、`VfxPalette`、`VFXSeed` 与公共 `pixel_vfx.gdshaderinc`。

## 文件清单

| 文件 | 角色 | 说明 |
| :--- | :--- | :--- |
| `explosion_timing.tres` | 时序契约 | 标准 `VFXTiming`（`windup=2.40` / `duration=1.40` / `recovery=1.70` / 6 条 `VFXHitCue` 锚点） |
| `explosion.tscn` / `explosion_logic.gd` | 主世界逻辑层 | `VFXTiming` 驱动 4 阶段状态机、中性双 `PointLight2D` 染色、引爆瞬时 `intersect_shape` 查询、`hit_cue_requested` 打击信号与 100% 复位兜底 |
| `explosion_visual.tscn` / `explosion_visual.gd` | 离屏视觉层 | 拆分 `ColorLayer`（`Mix` 实体/抖动）与 `LightLayer`（`Add` 辉光 + 同种子 `twin_of` 火花），接入 `VFXSeed` 与 `apply_palette()` |
| `explosion_debris.gd` | 纯视觉碎岩 | 挂于 `ColorLayer/Particles/DebrisRocks`：色板驱动 3 阶碎岩与 2 阶高温亮边，`VFXSeed` 锁定弹跳轨迹 |
| `crater_math.gdshaderinc` | 共享几何头 | 确定性弹坑边界与 8 条非均匀折线裂网（供 Color/Light 双层零偏移共用） |
| `crater_decal.gdshader` | ColorLayer Shader | 焦黑/浸透弹坑盆地与暗色裂槽 + 4×4 Bayer 硬抖动溶解（零硬编码 RGB） |
| `crater_ember_light.gdshader` | LightLayer Shader | `blend_add` 2 阶硬切余温裂纹与坑心辉光（零硬编码 RGB） |
| `magic_circle.gdshader` | LightLayer Shader | `blend_add` 极坐标魔法阵（含 `use_custom_mask` 扩展位）/ 16 FPS 锯齿气浪环 / 奇点星芒 |
| `explosion_pillar.gdshader` | ColorLayer Shader | `Mix` 5 阶量化收腰柱体/翻滚蘑菇云/气浪裙云，支持 `noise_turbulence` 与 `domain_offset` |
| `explosion_core_light.gdshader` | LightLayer Shader | `blend_add` 3 阶量化中心高能光柱（0.5s 收细熄灭）与蘑菇云喉部/裂隙辉光 |
| `demo_stage.tscn` / `demo_stage.gd` | 独立测试舞台 | 复用 `StageKnightCaster` + `StageTargetDummy`，支持 `[Space/左键]` 释放、`[Tab]` 换肤、`[R]` 打断复位、`[S]` 切种子 |

## 交互快捷键（`demo_stage.tscn`）

- **`[Space]` / `[左键]`**：默认靶心 / 鼠标地面落点释放爆裂魔法。
- **`[Tab]`**：循环切换调色板 `Fire (palette_fire.tres)` → `Water (palette_water.tres)` → `Arcane`（播放中支持实时换肤）。
- **`[R]`**：随时强制打断演出并 100% 干净还原 `CanvasModulate`、相机 Zoom/Offset、`Engine.time_scale`、`ScreenVFXLayer`、角色靶标与 `VFXPool(1/1)`。
- **`[S]`**：切换确定性随机种子（同步锁定魔法阵符文、弹坑裂网、柱体域扭曲、碎岩、全部粒子与相机震屏）。

## 接入示例

```gdscript
VFXPool.prewarm(EXPLOSION_LOGIC_SCENE, 1, false)
VFXPool.prewarm(EXPLOSION_VISUAL_SCENE, 1, true)
var exp := VFXPool.spawn_paired(
	EXPLOSION_LOGIC_SCENE,
	EXPLOSION_VISUAL_SCENE,
	target_pos,
	Vector2.RIGHT,
	{ "palette": preload("res://common/palettes/palette_fire.tres"), "seed": 2026 }
)
stage_director.bind_vfx_signals(exp)
```
