# Flying Swords (`effects/flying_swords/`)

六柄灵剑齐射像素风技能垂直切片：规则圆弧扇形部署 -> 随机出剑序蓄力齐射 -> C1 制动竖直悬停 -> 偏转停顿弧线归鞘与像素溶解。

## 架构与文件清单

- **逻辑与池化层（主世界）**：`flying_swords.tscn` + `flying_swords_logic.gd`（`FlyingSwordsLogic`）
  - 持有 `HitArea`（Layer 3 靶标检测）、`CasterAuraLight` / `ImpactLight`（`VfxSpace.GROUND_SCALE` 锁定）与 `ScreenVFXLayer`（终结一剑白闪 + 折射波）。
  - 向 `VFXStageDirector` 发出环境压暗、震屏、顿帧、命中锚点与复位信号，并通过 `sword_hit` 回调驱动木桩受击反馈。
- **纯视觉层（`PixelVFXLayer` 离屏）**：`flying_swords_visual.tscn` + `flying_swords_visual.gd`（`FlyingSwordsVisual`）及单剑单元 `sword_unit.tscn` + `sword_unit.gd`（`FlyingSwordUnit`，10 态确定性状态机含 `RETURN_AIM`）。
  - 零 `Tween`、零 `await create_timer`，全部运动与 12 点解析拖尾均由 `_elapsed` / `_anim_time` 确定性浮点驱动。
  - 由 `VFXSeed` 驱动 Fisher-Yates 随机洗牌出剑顺序，以及攻击/悬停/归位三段随机贝塞尔弧线。
- **着色器（零硬编码 RGB、零裸 `TIME`）**：
  - `flying_sword_shape.gdshaderinc`（32×12 逻辑像素剑形与 Bayer 4×4 溶解）
  - `flying_sword.gdshader` / `flying_sword_light.gdshader`（剑体 Mix + 灵纹脉冲 Add）
  - `sword_trail.gdshader` / `sword_trail_light.gdshader`（`Line2D` 阶梯化拖尾 Mix/Add）
  - `sword_shadow.gdshader`（2.5D 地面压扁椭圆投影）
  - `sword_overlay_light.gdshader`（`fx_mode` 0=部署光柱, 1=星芒闪光, 2=交叉斩击, 3=像素冲击环）
- **数据资源**：`flying_swords_palette.tres`（玉青银白 6 阶色板）与 `flying_swords_timing.tres`（6 次打击锚点）。

## 四阶段时序（主体 `3.40s` / 回池 `3.55s`）

| 阶段 | 时间窗 | 说明 |
| --- | --- | --- |
| 前摇部署 & 瞄准 | `0.00s – 0.55s` | 6 剑按规则 `34px` 圆弧扇形（`-65° ~ +65°`）依次光柱凝聚展开，并在 `0.22s–0.55s` 平滑转向目标 |
| 齐射打击（6 剑） | `0.55s – 1.83s` | 按多种子 Fisher-Yates 洗牌序齐射；每剑 `0.08s` 后拉蓄力（平滑过渡至发射角）+ `0.18s` 随机贝塞尔弧线突刺 + `0.22s` C1 制动；命中时刻 `0.81..1.61s`（第 6 剑重顿帧+强震屏+白闪折射） |
| 竖直悬停与偏转归鞘 | `1.83s – 2.87s` | `1.83s–2.02s` 竖直 `-90°` 高频微颤悬停；随后错峰进入 `RETURN_AIM`（`0.10s` 偏转对准扇位 + `0.10s` 闪光停顿且零提前拖尾），再执行 `0.25s` 随机弧线归位（`k=5` 于 `2.87s` 落位并伴随星芒与阻尼过冲） |
| 溶解收束 & 回池 | `3.16s – 3.55s` | `3.16s–3.40s` Bayer 4×4 像素抖动同步溶解剑体与地面投影，`3.55s` 安全回收逻辑与视觉节点 |

## 契约约定

- **空间**：全程遵循 `VfxSpace`（480×270、地面压扁比 `0.5`、`ARENA_BOUNDS` 钳制与分层 `z_index`）。
- **调色板与种子**：默认使用 `flying_swords_palette.tres`；通过 `apply_palette(palette)` 注入全部 Shader / `PointLight2D` / `GPUParticles2D`（Mix 层锁定 `hdr_scale = 1.0`），并经 `VFXSeed` 同步固定种子与 `twin_of` 光晕孪生。
- **对象池**：`VFXPool.spawn_paired` 配对生成；出/入池清空全部 12 条 `Line2D` 轨迹与 8 组 `GPUParticles2D`，杜绝复生拉丝与残留。

## 试炼场控制（`common/arena/vfx_arena.tscn`）

- `[4]`：选择 Flying Swords（左键或 `[Space]` 释放）
- `[Tab]`：循环切换色板（Native / Fire / Water / Arcane）
- `[S]`：切换确定性随机种子
- `[R]`：中断并复位全部活跃特效、相机与靶标
- 联系表截帧入口：`demo_cast_flying_swords`、`demo_cast_flying_swords_fire`、`demo_cast_flying_swords_water`
