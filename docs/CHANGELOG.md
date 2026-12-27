# CHANGELOG — 历史变更归档

> 本文件按时间倒序记录重要功能、架构重构与破坏性变更（Keep a Changelog 精简格式）。
> **读取约定**：会话启动时不默认读取，仅在排查历史或获批归档时按需查阅；同步规则见 `.agents/rules/docs-sync.md`。

## [Unreleased]

### Added
- 新增垂直切片 `effects/spirit_chains/`（锁天灵链伪 2.5D 四阶段 GPU 像素演出，总时长 `3.15s`）：5 份零外部贴图 Mix/Add 程序化 Shader（O/I 交替像素锁链、零 `atan()` 无缝空间涟漪与 8 向星芒、像素枪尖）、`SpiritChainsLayout` 确定性 3 地缚 + 4 天锁错峰 X 交错布局、`ChainUnit` 17 点衰减弦振与前后层级包裹、沿链 `emit_particle()` 重力断链碎块与 `twin_of` 火星、2 真实帧冲击帧与 `[R]` 全量清空复位、全链路 `VfxPalette` 换肤（玄金/寒冰），全部脚本 ≤250 行并注册至 `vfx_arena.tscn` `[5] Chains`。
- 新增垂直切片 `effects/flying_swords/`（六柄飞剑 2.5D GPU 像素特效，主体 `3.40s` + 收束回池 `0.15s`）：7 份零外部贴图 Mix/Add 程序化 Shader、10 态 `FlyingSwordUnit`（规则 34px 圆弧扇形、多种子 Fisher-Yates 随机出剑序与攻击/悬停/归位贝塞尔弧线、竖直 `-90°` 悬停、`RETURN_AIM` 偏转停顿过渡、12 点解析采样拖尾、2.5D 地面阴影）、8 组锁种子孪生粒子、第 6 剑重顿帧与白闪折射冲击环、全链路 `VfxPalette` 换肤，并注册至 `vfx_arena.tscn` `[4] Swords`。
- 新增垂直切片 `effects/talisman_array/`（镇妖符阵伪 2.5D 四阶段 GPU 像素演出，总时长 `3.55s`）：逻辑/三层视觉/后处理分离、11 份程序化 Shader、`MultiMesh` 驱动 68 道雨符 + 1 道巨型主镇符 + 69 处地面微涟漪（遵循 `VfxSpace` 椭圆压扁与 Y-Sort 分层）、精简空中 `1×12` 灵气细线（`RainStreaksLight` 28 粒子）、全链路 `VfxPalette` 换肤（道符金红/寒冰水系自动适配）、`VFXSeed` 确定性与 `VFXTiming` 10 锚点打击时序，并接入公用试炼场 `vfx_arena.tscn`。
- 新增全局 2.5D 空间标准常数类 `VfxSpace`（`common/vfx_space.gd`）：锁定 `GROUND_Y_SCALE = 0.5`、`HORIZON_Y = 162.0`（天空 60% / 地面 40%）、`ARENA_BOUNDS = Rect2(36, 174, 408, 84)` 与标准 4 层深度（`Z_GROUND_DECAL = -10` / `Z_ENTITY_YSORT = 0` / `Z_AIRBORNE = 10` / `SCREEN_VFX_CANVAS_LAYER = 50`），并提供椭圆转换与边界钳制辅助函数。
- 新增全项目唯一公用 2.5D 试炼场 `common/arena/`（`vfx_arena.tscn` / `vfx_arena.gd` / `vfx_arena_backdrop.gd` / `vfx_arena_reticle.gd`）：固定 40% 地面纵深与 2.5D 透视参考线、4 靶 `y_sort_enabled` 木桩阵列、唯一 `Camera2D` / `WorldEnvironment` Glow / `CanvasModulate`、多技能同屏并发（含 `reset_environment_requested` 活跃计数保护），以及与 `[1/2/3]`/`[Space]`/`[Tab]`/`[S]`/`[R]` 完全等价的可点击 HUD 按钮工具栏。
- `effects/explosion/` 增量文件：`explosion_timing.tres`（`VFXTiming` + 6 锚点）、`explosion_debris.gd`（色板驱动碎岩）、`crater_math.gdshaderinc` & `crater_ember_light.gdshader`（2.5D 阶梯弹坑与余温裂纹）、`explosion_cloud_field.gdshaderinc` & `explosion_core_light.gdshader`（连续翻卷蘑菇云场与克制 HDR 核心光层）；`demo_stage` 支持 `[Tab]` 火/水/奥术实时换肤与 `[S]` 随机种子切换。
- `effects/great_fireball/` 增量文件：`great_fireball_timing.tres`（`VFXTiming` + `cast`/`impact` 打击锚点）、`great_fireball_impact.gd`（物理探测/64 向遮挡/调色板采样/确定性火星辅助类）、`great_fireball_field.gdshaderinc`（共享 SDF 与 `noise_turbulence` 调制）与 `great_fireball_light.gdshader`（`blend_add` 发光层）；`demo_stage` 新增可扩展 `test_palettes` 数组、`Tab` 键实时切换 `palette_fire.tres` ↔ `palette_water.tres` 及右上角 `PaletteLabel`。
- 新增 `VfxPalette` 数据驱动换肤与元素风格资源（`common/vfx_palette.gd`）及 2 份示例预设 `common/palettes/palette_fire.tres`（赤红高发光、负重力）、`palette_water.tres`（冰蓝低泛光、正重力）；在 `VFXPalettes` 增补 `to_vfx_palette()` 桥接，在 `VFXPool` 与 `HitSparkVFX` 接入鸭子类型 `apply_palette(palette)`（支持 `null` 复原防复用串色），并明确禁止在技能 Shader 中硬编码 RGB。
- Phase 1 公共层与治理层升级：新增 `common/pixel_vfx.gdshaderinc`、`pixel_dither.gdshader`、`pixel_light.gdshader`（Color/Soft/Light 三层像素材质规范）、`VFXPalettes`（22 组暗→亮预设 + LDR/HDR `RGBAF` 1D 色表）、`VFXSeed`（确定性种子与 `twin_of` 光晕孪生）、`VFXTiming` / `VFXHitCue`（Act Timing 打击感时序契约）。
- 移植 `common/stage_actor/` 公共预览角色：`StageKnightCaster`（3D 投影骑士骨架、11 种武器、4 套预设动作与残影）及 `StageTargetDummy`（Layer 3 弹簧稻草靶标、7 元素染色与稻草迸溅），供 `demo_stage.tscn` 复用调试（正式导出时剔除）。
- 新增 `tools/capture_contact_sheet.gd` + `tools/render_sheet.ps1`（Vulkan `--fixed-fps` 多帧联系表截帧自检）、`tools/vfx_lint.gd`（静态与场景规范 Lint，接入 `verify.ps1 -StrictLint`）及 `.agents/skills/vfx-craft/SKILL.md`（GPU 像素特效工艺指南）。
- 提升可复用演出基础设施至 `common/`：新增主视口顶层后处理层 `ScreenVFXLayer`（`common/screen_vfx_layer.tscn` / `.gd`，含 `impact_frame.gdshader` 与 `shockwave.gdshader`）及通用舞台导演器 `VFXStageDirector`（`common/vfx_stage_director.gd`，鸭子类型信号协议 + 真实挂钟防卡死顿帧）。
- 新增垂直切片 `effects/explosion/`（惠惠「爆裂魔法」伪 2.5D 四阶段完整演出，总时长 `5.50s`）：逻辑/视觉/后处理三层分离、3 个程序化 Shader（`magic_circle.gdshader` 含 `use_custom_mask` 黑白贴图扩展位、`explosion_pillar.gdshader` 5 阶量化火柱与穹顶、`crater_decal.gdshader` 余温冷却弹坑）、`VFXPool` 常驻 1 实例复用、冲击帧中途打断全量复位、`demo_stage` 测试舞台与模块 `README.md`。
- 建立 `.agents/` Agent 治理层（`rules/gdscript.md`、`rules/docs-sync.md`、空 `.gdignore`）与 `docs/` 外置记忆层（`ARCHITECTURE.md`、`TASKS.md`、`CHANGELOG.md`、空 `.gdignore`）。

### Changed
- 适配 `GreatFireball` / `ForgingSpark` 支持可选 2.5D 落点 `target_pos` 与虚拟地面 `ground_y`（爆裂底部按 `VfxSpace.GROUND_Y_SCALE` 椭圆贴地裁剪，火星在落点深度平面弹跳），并在 `vfx_arena.tscn` 移除底边 `ArenaFloor` 硬碰撞条，解决火球始终落至屏幕最底部的问题。
- 最小侵入对齐 `effects/great_fireball/`、`effects/explosion/`、`effects/talisman_array/` 全部地面压扁比（`scale.y` / `GROUND_SCALE`）、局部光源倾角、胶囊/涟漪椭圆半轴及 4 层 `z_index` 至 `VfxSpace` 契约（不改动核心 Shader 视觉与逻辑）；将 `project.godot` 主场景切换至 `res://common/arena/vfx_arena.tscn`。
- 同步更新 `docs/ARCHITECTURE.md`、`.agents/skills/vfx-craft/SKILL.md`、`AGENTS.md`、`docs/TASKS.md`、`common/README.md` 与三技能 `README.md`，固化「新技能统一注册到 `vfx_arena.tscn` 测试，禁止自建独立背景与相机」硬性规范。

### Removed
- 彻底移除 3 个技能切片各自维护的旧独立测试舞台（含 `.uid`，共 9 个文件）：`effects/great_fireball/demo_stage.*`、`effects/explosion/demo_stage.*`、`effects/talisman_array/demo_stage.*`。

### Changed (Previous)
- 重构 `effects/explosion/` 接入新版 GPU 像素特效架构并完成核爆蘑菇云多轮视觉打磨：接入 `VFXTiming` / `hit_cue_requested` / `VFXSeed` / `VfxPalette` 与 `ColorLayer`-`LightLayer` 分层（零硬编码 RGB、禁裸 `TIME`）；云体改为无接缝连续多球翻卷 SDF、双相位环形涡流、紧凑非对称基浪（约云冠 55%–60% 宽）、3D 有限差分伪法线、火焰内照反光与延迟由外向内冷却曲线（爆发期全云团保持 3D 火焰色，末段自然冷却为灰烟）；弹坑升级为 10 条渐细蛛网裂纹与 `FRAGCOORD` Bayer 溶解；`demo_stage` 升级为 `StageKnightCaster` + 3× `StageTargetDummy`。
- 重构 `effects/great_fireball/` 接入新版 GPU 像素特效架构：`great_fireball.gd` 拆瘦至 491 行并接入 `VFXTiming` / `hit_cue_requested` / `VFXSeed` / `VfxPalette`；Shader 全面切换 `#include "res://common/pixel_vfx.gdshaderinc"`、显式 `anim_time`、`pvfx_imod` 与动态 `color_ramp`（零硬编码 RGB、禁裸 `TIME`）；`GreatFireballVisual` 与 `ForgingSparkVisual` 落实 `Color`/`Soft`（Mix，`hdr_scale=1.0`）与 `Light`（`blend_add` + 3 组同种子 Light Twin / `SparkLightOverlay`）分层，物理火星同步换肤与重力联动；`demo_stage` 替换接入 `StageKnightCaster` + `StageTargetDummy` + `VFXStageDirector` 与克制 Forward+ `Glow` 并移除 `TargetWall`（`[W]` 改为开关标靶）。
- 升级 `VFXPool`（支持 `params["target_parent"]` 双层 `PixelVFXLayer` 分桶路由并固化标准 `params` 与 `BAKED` 预留位契约）、`VFXStageDirector`（新增 `trigger_hit_cue` 与 `deterministic_shake_seed`）及 `HitSparkVFX`（支持可选种子/镜像/倍速/色板/发光倍率）。
- 放宽治理约束：单脚本建议行数上限与 `docs/ARCHITECTURE.md` 容量上限均调整为 **500 行**；更新 `AGENTS.md`、`.agents/rules/gdscript.md`、`.agents/rules/docs-sync.md`、`.gitignore`（忽略 `records/`）与 `common/README.md`。
- 更新 `common/README.md`，补充 `ScreenVFXLayer` 与 `VFXStageDirector` 接入说明。
- 升级仓库为按领域垂直切片架构：新建 `effects/` 父目录并迁入 `great_fireball/`（完整保留全部 `.uid` 与 `uid://`），同步更新 `project.godot` 主场景路径与 `tools/verify.ps1` 切片路径校验。
- 放宽 `docs/ARCHITECTURE.md` 全局约束：移除全局「零外部贴图/纯程序化」与「统一 5 色阶火球色板」限制，使仓库支持特效、人物、动作、背景等通用像素风资产（含贴图与精灵表）。
- 精简根目录 `AGENTS.md`（移除旧根 `ARCHITECTURE.md` 与 `TASKS.md`），补全 `.gitignore` 系统与临时文件忽略规则。

### Fixed
- 修复 `effects/great_fireball/demo_stage` 稻草标靶无受击判定问题：将发射参数 `"caster"` 从场景根 `DemoStage` 修正为 `StageKnightCaster`，并将 `GreatFireball` 自碰撞过滤改为基于 `is_ancestor_of()`，同步补充 `_activation_gen` 代数保护防止对象池复用时延迟回调竞态。
- 修复 `effects/great_fireball/` 中撞击 `StageTargetDummy` 时爆炸点被短距射线误吸至后墙，以及正重力水雾大团沉穿地面的视觉问题；柔化并收敛主世界 `PointLight2D` 爆闪圆盘与水球爆闪能量。

## 2026-12-26

### Added
- (`3da0e96`) 新增全局泛型对象池 `VFXPool`（`common/vfx_pool.gd`）、一次性粒子模板 `HitSparkVFX`（`common/hit_spark_vfx.gd`）与自动化校验脚本 `tools/verify.ps1`。
- (`0b3a825`) 建立 Godot 4.8 防斜像素渲染层 `PixelVFXLayer` / `PixelVFXWrapper` 及首个独立特效「豪火球之术」（64 向世界射线极坐标遮挡爆裂、物理反弹打铁火星 `ForgingSpark` 与独立预览舞台 `demo_stage`）。

### Changed
- (`3da0e96`) 合并原 `autoload/` 与 `vfx/` 至公共目录 `common/`；豪火球与打铁火星全面接入 `VFXPool` 对象池并完成防拉丝与切图清理去重审计。
