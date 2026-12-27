# ARCHITECTURE.md — 长期静态架构记忆

> 本文件保存低频变化的全局架构、模块契约、核心流程与设计决策。新会话请先读本文件 + `docs/TASKS.md`，再按需读取目标模块，避免盲扫全仓。

## 1. 项目基线与硬性约束

- **引擎与入口**：Godot `4.8.stable`（Forward+），GDScript 2.0 静态类型；唯一公用主场景 `res://common/arena/vfx_arena.tscn`。
- **分辨率与拉伸**：基准逻辑分辨率 `480x270`，`window/stretch/mode = "canvas_items"`，兼容 `Stretch Aspect = expand` 宽屏适配。
- **物理层约定**（`project.godot`）：`Layer 1 = World`（地形/墙体、64 向遮挡射线与火星反弹）、`Layer 2 = Projectile`（火球投射物）、`Layer 3 = Enemy`（敌人）。
- **渲染管线定位（最高准则）**：中大型技能与全屏大招坚定走 **Godot 4.8 Forward+ GPU Shader + `GPUParticles2D` + `ScreenVFXLayer` 屏幕后处理**；**严禁**引入运行时 CPU 逐像素软件光栅化（`Image.set_pixel` 每帧上传纹理）；高频小尺寸反馈特效仅在 `VFXPool` 契约层预留离线 `BAKED`（`AnimatedSprite2D` / `SpriteFrames`）接入位。
- **像素美术硬约束**：所有采样器与节点显式锁定 `Nearest`；`Gradient` 用 `Constant` 硬切换；Shader 用 `discard` 硬裁剪；离屏 `SubViewport` 强制 `msaa_2d = Viewport.MSAA_DISABLED`。
- **确定性与体积约束**：特效 Shader 禁止读取裸 `TIME`（统一使用 `anim_time` uniform）；`GPUParticles2D` 强制 `use_fixed_seed = true` 并经 `VFXSeed` 派生；单脚本建议 **≤ 500 行**。

## 2. 目录架构与完整文件 / UID 索引

```text
Material/
├── .agents/                  # Agent 治理层（含空 .gdignore）
│   ├── rules/                # gdscript.md (*.gd) + docs-sync.md (always_on)
│   └── skills/vfx-craft/     # SKILL.md：GPU 像素特效开发与联系表自检工作流
├── docs/                     # 外置记忆层（含空 .gdignore）
│   ├── ARCHITECTURE.md       # 本文件：长期静态架构与 UID 索引（<=500 行）
│   ├── TASKS.md              # 短期动态记忆：进度、待办、踩坑、模板（<=100 行）
│   └── CHANGELOG.md          # 历史变更归档（按需查阅，启动不默认读取）
├── AGENTS.md                 # 根目录 Agent 总治理入口
├── project.godot             # 本地预览工程配置（移植时无需复制）
├── common/                   # 全局通用基础设施（对象池 + 防斜像素 + 后处理 + 导演器 + 2.5D 空间 + Shader 库 + 色板/种子/时序）
│   ├── arena/                # 全项目唯一公用 2.5D 试炼场 vfx_arena.tscn（导出游戏时剔除）
│   └── stage_actor/          # 公共预览舞台角色（3D 投影骑士 + 弹簧稻草靶标，导出游戏时剔除）
├── effects/                  # 特效业务领域（垂直切片父目录，仅含生产资产与 README）
│   ├── great_fireball/       # 切片 1：豪火球之术
│   ├── explosion/            # 切片 2：爆裂魔法（伪 2.5D 四阶段演出）
│   ├── talisman_array/       # 切片 3：镇妖符阵（伪 2.5D 多符雨 + 主镇符）
│   ├── flying_swords/        # 切片 4：六柄飞剑（规则圆弧扇形 + 随机贝塞尔齐射）
│   └── spirit_chains/        # 切片 5：锁天灵链（天地错峰交错锁链 + 中心崩碎爆裂）
└── tools/                    # 自动化校验、Lint 与 Vulkan 联系表截帧工具（含 .gdignore）
```

> **领域扩展约定**：所有新特效均放在 `effects/<snake_case>/`；后续若出现非特效领域（人物、动作、背景等），新增与 `effects/` 同级的根目录（如 `characters/`、`actions/`、`backgrounds/`），内部继续按功能垂直切片。各切片自包含其脚本、场景、Shader 或像素贴图/精灵表，保证整目录独立可移植。

| 文件路径 | 类名 / 全局名 | UID | 核心职责 |
| :--- | :--- | :--- | :--- |
| `common/vfx_pool.gd` | Autoload `VFXPool` | `uid://da5pgdd8uh8kh` | 全局泛型对象池单例（**禁**声明 `class_name VFXPool`） |
| `common/pixel_vfx_layer.tscn` | — | `uid://buagcu3kge1ki` | 全局相机同步离屏渲染层场景 |
| `common/pixel_vfx_layer.gd` | `PixelVFXLayer` | `uid://bn30o0e3hcg3h` | 同步主相机、宽屏偶数尺寸自适应、自动注册默认 `vfx_root` |
| `common/pixel_vfx_wrapper.tscn` | — | `uid://iol7teon44h1` | 局部 `128x128` Y-Sort / Z-Index 离屏容器场景 |
| `common/pixel_vfx_wrapper.gd` | `PixelVFXWrapper` | `uid://bnegcwoq0hip5` | 局部 `SubViewport` 像素锁定与中心挂载封装 |
| `common/hit_spark_vfx.gd` | `HitSparkVFX` | `uid://763ek3p21f12` | 一次性 `GPUParticles2D` 对象池模板（浮点倒计时，无 `await`） |
| `common/screen_vfx_layer.tscn` | — | `—` | 主视口顶层后处理场景（`CanvasLayer layer=50`：折射波/白闪/黑白冲击帧） |
| `common/screen_vfx_layer.gd` | `ScreenVFXLayer` | `uid://d4kgt6i4i5q2` | 顶层屏幕后处理控制、世界坐标→`SCREEN_UV` 投影与 `reset_immediate()` 兜底 |
| `common/impact_frame.gdshader` | Shader | `uid://b2krrllt1lias` | 全屏二值化黑白高对比度冲击帧 + 番剧集中线 + 极性反转 |
| `common/shockwave.gdshader` | Shader | `uid://dtejleohh7bvy` | 基于 `hint_screen_texture` 的像素对齐径向空气折射波（含 R/B 色散） |
| `common/vfx_stage_director.gd` | `VFXStageDirector` | `uid://cakwsmep00wym` | 通用舞台演出导演器（压暗/镜头缩放/整数震屏/`trigger_hit_cue`/真实时钟防卡死顿帧） |
| `common/pixel_vfx.gdshaderinc` | Shader Include | `uid://ckhgusxls2ojt` | 公共 GPU 像素 Shader 库（`pvfx_imod`/对齐/抽帧/噪声/`smin`/Bayer/软透/色板） |
| `common/pixel_dither.gdshader` | Shader | `uid://dwxsboilart8s` | Color/Soft 标准材质（1-bit 硬裁 / 32 阶 Bayer 柔透 + 色板吸附 + HDR） |
| `common/pixel_light.gdshader` | Shader | `uid://d3axaw55idim7` | Light 标准材质（`blend_add` + `light_strength` + 可选阶梯量化） |
| `common/vfx_palettes.gd` | `VFXPalettes` | `uid://b6xj4ytgof8a0` | 22 组内置暗→亮像素色板、`fit()`、`Constant` 硬切 `Gradient`、HDR 1D 色表与 `to_vfx_palette()` |
| `common/vfx_palette.gd` | `VfxPalette` | `uid://dwbi8qovt2ady` | 数据驱动换肤与元素风格 `Resource`（色阶/光源/HDR 泛光/粒子渐变/可选重力与湍流覆盖） |
| `common/palettes/palette_fire.tres` / `palette_water.tres` | `VfxPalette` 预设 | `—` | 标准元素示例预设：赤红高发光负重力火焰、冰蓝低泛光正重力水流 |
| `common/vfx_hit_cue.gd` | `VFXHitCue` | `uid://bumfo5oku3mmt` | 单次命中打击锚点资源（顿帧/震屏/推力/染色/音效相位 `tag`） |
| `common/vfx_timing.gd` | `VFXTiming` | `uid://bu7vouokesk8s` | Act Timing 时序契约资源（`windup`/`duration`/`recovery`/`hits`） |
| `common/vfx_seed.gd` | `VFXSeed` | `uid://bmly85bq7dvha` | 确定性随机种子派生与 `GPUParticles2D.use_fixed_seed` 锁定（含 `twin_of`） |
| `common/vfx_space.gd` | `VfxSpace` | `uid://6rdqpno0lfxp` | 全局 2.5D 空间常数（`GROUND_Y_SCALE=0.5`、`HORIZON_Y=162` 地面 40%、`ARENA_BOUNDS`、4 层深度）与椭圆/钳制辅助 |
| `common/arena/vfx_arena.tscn` / `.gd` | 唯一试炼场 | `uid://breatj7vnqmpl` | 全仓唯一预览道场（Glow/`CanvasModulate`/相机/木桩 Y-Sort/多技能并发/键鼠双模 HUD；无底边硬地面；导出剔除） |
| `common/arena/vfx_arena_backdrop.gd` | `VfxArenaBackdrop` | `uid://cxcpbelpwasto` | 程序化暮夜远景地平线、2.5D 透视石板线、`ARENA_BOUNDS` 镶边与 `0.5` 椭圆标尺 |
| `common/arena/vfx_arena_reticle.gd` | `VfxArenaReticle` | `uid://b8ec4ehrlgqcw` | 跟随指针的 2.5D 像素椭圆落点准星（锁定 `Z_GROUND_DECAL`） |
| `common/stage_actor/knight_rig_solver.gd` | `KnightRigSolver` | `uid://cu72hrijr34g0` | 3D 投影骑士骨架 IK 解算器、12 FPS 轨道与 4 套常用动作预设 |
| `common/stage_actor/knight_rig_weapons.gd` | `KnightRigWeapons` | `uid://hhr5w3lvcqlo` | 11 种骑士武器程序化像素光栅绘制器 |
| `common/stage_actor/knight_rig_renderer.gd` | `KnightRigRenderer` | `uid://ua7jfg5pek` | 深度缓冲 4 阶平涂描边光栅器（静态缓存 + 树退出自动清理） |
| `common/stage_actor/stage_knight_caster.tscn` / `.gd` | `StageKnightCaster` | `uid://cai3gr63w03lr` | 公共预览舞台施法者（残影/朝向/关节世界坐标；导出剔除） |
| `common/stage_actor/stage_target_dummy.tscn` / `.gd` | `StageTargetDummy` | `uid://6j0hxwn3ntbm` | 公共预览舞台 Layer 3 弹簧稻草靶标（7 元素染色/稻草迸溅；导出剔除） |
| `tools/capture_contact_sheet.gd` / `render_sheet.ps1` | Tool | `—` | Vulkan `--fixed-fps` 多帧关键帧联系表截帧工具（输出 `records/`） |
| `tools/vfx_lint.gd` | Tool | `—` | Headless 静态与场景 VFX Lint（禁裸 `TIME`/种子/`MSAA`/过滤/预算/500 行） |
| `effects/great_fireball/great_fireball.tscn` | — | `uid://ccbg571agqv2k` | 火球主世界逻辑场景（`Area2D` + `PointLight2D` + `RemoteTransform2D`，绑定默认时序与色板） |
| `effects/great_fireball/great_fireball.gd` | `GreatFireball` | `uid://df43rbk8rid7t` | 状态机、碰撞、`VFXTiming`/`hit_cue_requested`、`VFXSeed`、`VfxPalette`、`_activation_gen` 入池协议 |
| `effects/great_fireball/great_fireball_impact.gd` | `GreatFireballImpact` | `uid://dv4o1lc8kk3p1` | 碰撞排除、表面探测、64 向遮挡、调色板色阶采样与确定性火星生成 |
| `effects/great_fireball/great_fireball_timing.tres` | `VFXTiming` 预设 | `—` | 豪火球前摇/爆发/后摇时序与 `cast`/`impact` 打击锚点资源 |
| `effects/great_fireball/great_fireball_visual.tscn` | — | `uid://6mpm8gkfsk6s` | 离屏分层视觉（`ColorLayer` Soft/Mix + `LightLayer` Add 与 3 组 `twin_of` 粒子，全锁固定种子） |
| `effects/great_fireball/great_fireball_visual.gd` | `GreatFireballVisual` | `uid://bj7abmidqrbvd` | `apply_palette()`（Color 锁 `hdr_scale=1.0`）、`VFXSeed`、`anim_time` 驱动与 4 步防拉丝激活 |
| `effects/great_fireball/great_fireball_field.gdshaderinc` | Shader Include | `uid://haganu1ljdg4` | 共享像素 SDF、流线/爆裂温度场与 `noise_turbulence` 调制函数 |
| `effects/great_fireball/great_fireball.gdshader` | Shader | `uid://qh6rfc5nxy3r` | Color 层（Mix、`pixel_vfx.gdshaderinc`、`anim_time`、`color_ramp`、Bayer 抖动消散、64 向遮挡） |
| `effects/great_fireball/great_fireball_light.gdshader` | Shader | `uid://dws84bkgtgu0j` | Light 层（`blend_add` + 64 向遮挡 + 仅高温核心/激波亮边/命中闪光） |
| `effects/great_fireball/forging_spark.tscn` | — | `uid://c5bchd5mk6lne` | 独立物理火星/水珠场景（`CharacterBody2D` + 微型 `PointLight2D` + 默认色板） |
| `effects/great_fireball/forging_spark.gd` | `ForgingSpark` | `uid://coao77pspq3pr` | 元素重力联动、阻力/确定性弹性反弹、色板光色冷却、对象池协议 |
| `effects/great_fireball/forging_spark_visual.tscn` | — | `uid://yrgkwm37akts` | 火星/水珠离屏纯视觉场景（Mix 主层 + `SparkLightOverlay` Add 高光层） |
| `effects/great_fireball/forging_spark_visual.gd` | `ForgingSparkVisual` | `uid://bms72pfqcfrm4` | `apply_palette()` 分离绘制 `0.24s` Mix 像素拖尾与 Add 火头/反弹 `5x5` 十字星芒（`Z_AIRBORNE`） |
| `effects/explosion/explosion_timing.tres` | `VFXTiming` 预设 | `—` | 爆裂魔法四阶段与 6 锚点（含引爆重顿帧/震屏）时序契约 |
| `effects/explosion/explosion.tscn` | — | `—` | 爆裂魔法主世界逻辑场景（`DamageArea` + 中性双 `PointLight2D` + `ScreenVFXLayer`） |
| `effects/explosion/explosion_logic.gd` | `ExplosionLogic` | `uid://dvdusq1l7ihjp` | `VFXTiming` 驱动 4 阶段状态机、`hit_cue_requested`、`VFXSeed`、`VfxPalette` 与全量复位兜底 |
| `effects/explosion/explosion_visual.tscn` / `explosion_visual.gd` | `ExplosionVisual` | `uid://d14kdhhctjfbr` | 离屏 `ColorLayer`（Mix/32 阶柔透余烟）+ `LightLayer`（Add + `twin_of`）分层总控与 `apply_palette()` |
| `effects/explosion/explosion_debris.gd` | `ExplosionDebris` | `uid://dn6akix3dherg` | 色板驱动 3 阶碎岩与 2 阶高亮边、重力联动与 `VFXSeed` 确定性弹跳 |
| `effects/explosion/crater_math.gdshaderinc` | Shader Include | `uid://p3xge8at3drp` | 无接缝笛卡尔 2.5D 阶梯弹坑、飞溅碎石与 10 条蛛网裂纹共享几何场 |
| `effects/explosion/crater_decal.gdshader` / `crater_ember_light.gdshader` | Color/Light Shader | `uid://gcjyuxpqc6s4` / `uid://bvpr1dvxasyh6` | 弹坑暗色盆地与外向内冷却余温裂纹辉光（`FRAGCOORD` Bayer 溶解） |
| `effects/explosion/magic_circle.gdshader` | Shader | `uid://tf2r8oyn70f5` | `LightLayer` 像素符文魔法阵（含 `use_custom_mask`）/气浪环/奇点星芒 |
| `effects/explosion/explosion_cloud_field.gdshaderinc` | Shader Include | `uid://hcrkw2denn4s` | 连续多球翻卷积云 SDF、双相位环形涡流、紧凑基浪、3D 伪法线与延迟外向内冷却场 |
| `effects/explosion/explosion_pillar.gdshader` / `explosion_core_light.gdshader` | Color/Light Shader | `uid://d2ng1mnqddvik` / `uid://dqesgnuxvhvr8` | 3D 受光火焰云体 + Bayer 抖动过渡浓烟，以及克制核心光柱/内腔 HDR 辉光 |
| `effects/talisman_array/talisman_array.tscn` / `talisman_array_logic.gd` | `TalismanArrayLogic` | `uid://da3m27rhi0aao` | 镇妖符阵主世界逻辑（`VfxSpace` 胶囊伤害区、双 `PointLight2D`、`ScreenVFXLayer`、`hit_cue_requested`） |
| `effects/talisman_array/talisman_array_visual.tscn` / `talisman_array_visual.gd` | `TalismanArrayVisual` | `uid://dewidl6e8plmr` | 离屏三层视觉（`VfxSpace` 地面 `-10..-6` / 符牌 `0..5` / 粒子光束 `10..13` 与 10 组锁种子粒子） |
| `effects/talisman_array/talisman_card_field.gd` | `TalismanCardField` | `uid://dqi7db7o6ypfm` | 68 雨符 + 1 主镇符 + 69 微涟漪 `MultiMesh` 管理器（半轴与涟漪派生自 `VfxSpace.GROUND_Y_SCALE`） |
| `effects/talisman_array/talisman_*.gdshader` / `*.gdshaderinc` | Shaders | `uid://jqtgjqj7168r` 等 | 地面法阵、符牌书法、冲击波、光束、涟漪与粒子辉光 Shader 组（详见切片 `README.md`） |
| `effects/talisman_array/talisman_array_palette.tres` / `_timing.tres` | 资源预设 | `—` | 6 阶默认朱砂金色板与 10 锚点 `VFXTiming` 时序资源 |
| `effects/flying_swords/flying_swords.tscn` / `flying_swords_logic.gd` | `FlyingSwordsLogic` | `uid://cacj3fjaitg0a` | 六柄飞剑主世界逻辑（`HitArea` Layer 3 椭圆过滤、双 `PointLight2D`、`ScreenVFXLayer`、`hit_cue_requested`） |
| `effects/flying_swords/flying_swords_visual.tscn` / `flying_swords_visual.gd` | `FlyingSwordsVisual` | `uid://c5b51jttmhbxw` | 离屏视觉总控（`VFXSeed` 洗牌路线、3 组轮换火花 + 终结重火花 8 组锁种子孪生粒子、双 `CrossSlash` 与双层冲击环） |
| `effects/flying_swords/sword_unit.tscn` / `sword_unit.gd` | `FlyingSwordUnit` | `uid://c20pqso52is84` | 单剑 10 态确定性单元（34px 规则圆弧扇形、C1 随机贝塞尔、竖直悬停、`RETURN_AIM` 偏转停顿、12 点解析拖尾、2.5D 阴影） |
| `effects/flying_swords/flying_sword*.gdshader*` / `sword_*.gdshader` | Shaders | `uid://djatxh3njxcmi` 等 | 零外部贴图 Mix/Add 程序化剑形、双层阶梯拖尾、贴地阴影与多模式光束/星芒/十字剑气/冲击环 Shader 组 |
| `effects/flying_swords/flying_swords_palette.tres` / `_timing.tres` | 资源预设 | `—` | 默认 6 阶青白灵剑 `VfxPalette` 与 6 锚点 `VFXTiming` 时序资源 |
| `effects/spirit_chains/spirit_chains.tscn` / `spirit_chains_logic.gd` | `SpiritChainsLogic` | `uid://b1lyij5yj67tb` | 锁天灵链主世界逻辑（`DamageArea` Layer 3、`GroundLight`/`CoreLight`、`ScreenVFXLayer`、`hit_cue_requested`） |
| `effects/spirit_chains/spirit_chains_visual.tscn` / `spirit_chains_visual.gd` | `SpiritChainsVisual` | `uid://bnxdlc07772nd` | 离屏三层视觉总控（3 地缚 + 4 天锁涟漪、4 钉地微涟漪、7 条锁链、Soft 尘土与 `twin_of` 崩碎/火花粒子） |
| `effects/spirit_chains/chain_unit.tscn` / `chain_unit.gd` | `ChainUnit` | `uid://cuc7cv0v6sbg3` | 单链单元（Mix/Add 双 `Line2D` 17 点弦振、枪尖锚点、`9px/1.0` 前景与 `7px/0.62` 后景层级） |
| `effects/spirit_chains/spirit_chains_layout.gd` | `SpiritChainsLayout` | `uid://dknksgk4mjowi` | 确定性 2.5D 天地 7 锚点与 X 交错射线落点布局器（遵循 `VfxSpace.GROUND_Y_SCALE` 与地平线钳制） |
| `effects/spirit_chains/*.gdshader` / `*_palette.tres` / `*_timing.tres` | Shaders / 预设 | `uid://cfkhoael6qkrq` 等 | 零外部贴图 O/I 锁链（Mix/Add）、零 `atan()` 无缝涟漪（含 8 向星芒）、像素枪尖、6 阶玄金色板与 9 锚点时序 |

## 3. 模块职责与对外契约

### 3.1 `common/` 公共基础设施
- **`VFXPool`（`common/vfx_pool.gd`，Autoload）**：
  - 按 `PackedScene` 分桶管理休眠节点；新增特效无需改池代码。
  - 容器注册：`register_vfx_root(vfx_root)` / `register_world_root(world_root)`，绑定 `tree_exiting`（`CONNECT_ONE_SHOT`）自动切图清理。
  - API：`prewarm(scene, count, is_visual)`、`spawn_visual(scene, pos, rot, params)`、`spawn_paired(logic_scene, visual_scene, pos, dir, params)`、`recycle(node)`（`_in_pool` 幂等保护）、`get_pool_count(scene)`。
  - **标准出池 `params` 约定键**：`seed` / `take`、`palette`（推荐 `VfxPalette`，兼容 `PackedColorArray` / `palette_preset`）、`light_scale`、`flip`、`speed_scale`、`target_parent`（支持双层 `PixelVFXLayer` 同场景分桶池化，`_acquire` 按父节点精确匹配不误弃存活兄弟节点）。
  - **离线 `BAKED` 预留位**：高频小尺寸特效可用 `Node2D` + `AnimatedSprite2D`（可选 Color/Light 双层 `.res` `SpriteFrames`、`centered=false`、`offset=-pivot`、`Nearest`）按鸭子类型接入 `spawn_visual()`。
  - 鸭子类型入池协议：`signal pool_finished(node)`、`activate_from_pool(data: Dictionary)`、`deactivate_to_pool()`、`apply_palette(palette: VfxPalette)`（可选，传 `null` 回退默认配色防复用串色）。
- **`PixelVFXLayer`（`common/pixel_vfx_layer.gd`）**：`CanvasLayer (process_priority=100)`，自动入组 `&"pixel_vfx_layer"`，监听 `size_changed` 动态同步偶数尺寸 `SubViewport` 并 `1:1` 居中放置 `DisplayRect`；`register_as_default_pool_root == true` 时自动注册 `vfx_root`。另提供兼容非池化接口 `spawn_vfx(scene, world_pos, rot)`。
- **`PixelVFXWrapper`（`common/pixel_vfx_wrapper.gd`）**：局部 `128x128` 离屏容器，支持参与主世界 Y-Sort / Z-Index，接口 `spawn_local_vfx(scene)`。
- **`HitSparkVFX`（`common/hit_spark_vfx.gd`）**：继承 `GPUParticles2D`，用 `_process(delta)` 浮点倒计时等待 `lifetime / speed_scale + extra_tail_margin` 后回池。
- **`ScreenVFXLayer`（`common/screen_vfx_layer.tscn` / `.gd`）**：主视口顶层 `CanvasLayer (layer=50)`，必须在主视口高于 `PixelVFXLayer` 挂载，确保 `hint_screen_texture` 完整采样主世界 + 特效层合成画面；管理二值化冲击帧、白闪与像素对齐径向折射波，入池/打断/离树必须调用 `reset_immediate()` 显式隐藏。
- **`VFXStageDirector`（`common/vfx_stage_director.gd`）**：非 Autoload 轻量节点（`process_priority = 0`，早于 `PixelVFXLayer` 的 `100`）；`bind_vfx_signals(source)` 按鸭子类型判重绑定 `atmosphere_darken_requested`、`camera_zoom_requested`、`camera_shake_requested`、`hitstop_requested`（基于 `Time.get_ticks_usec()` 真实挂钟防卡死）、`hit_cue_requested`（直连 `trigger_hit_cue(cue)`）与 `reset_environment_requested`；支持 `deterministic_shake_seed` 锁定震屏复现。
- **Color/Soft/Light 三层标准材质与 Shader 库（`common/pixel_vfx.gdshaderinc` + `pixel_dither.gdshader` + `pixel_light.gdshader`）**：Color 层 4×4 Bayer 1-bit 硬裁 + 色板吸附；Soft 层 `translucent=true` 32 阶 Bayer 柔透（杜绝棋盘格假烟）；Light 层 `blend_add` 叠加发光。
- **色板 / 种子 / 时序契约（`VfxPalette` / `VFXPalettes` / `VFXSeed` / `VFXTiming` + `VFXHitCue`）**：`VfxPalette` 为数据驱动换肤 `Resource`（`color_ramp` / `light_color` / `light_energy` / `glow_intensity` / `particle_gradient` + 可选 `particle_gravity_y` / `noise_turbulence`），示例预设存于 `common/palettes/`（`palette_fire.tres` / `palette_water.tres`），**严禁在具体技能 Shader 中写死 RGB 色值**；`VFXPalettes` 提供 22 组预设及 `to_vfx_palette()` 桥接；`VFXSeed` 统一派生并支持 `&"twin_of"` 光晕孪生同种子；`VFXTiming` 声明前摇/主体/后摇/打击锚点并预留 `VFXHitCue.tag` 音效相位标识。
- **2.5D 空间与层级契约（`VfxSpace`，`common/vfx_space.gd`，硬性标准）**：
  - **基准常量**：基准视口 `VIEWPORT_SIZE = (480, 270)`；全局唯一地面压扁比 `GROUND_Y_SCALE = 0.5`（`GROUND_SCALE = Vector2(1, 0.5)`，圆投影为 2:1 椭圆）；统一地平线 `HORIZON_Y = 162.0`（天空 60% / 地面纵深 40%）；可交互地面活动区 `ARENA_BOUNDS = Rect2(36, 174, 408, 84)`；默认站位 `DEFAULT_CASTER_POS = (76, 218)`、`DEFAULT_TARGET_POS = (296, 218)`。
  - **标准 4 层渲染深度**：
    1. `Z_GROUND_DECAL = -10`（`-10..-6`）：地面贴花/阵图/弹坑/涟漪/地面气浪/准星。
    2. `Z_ENTITY_YSORT = 0`（`0..5`）：主世界 `y_sort_enabled` 角色/木桩阵列 + 离屏地表立牌（如符箓卡片）。
    3. `Z_AIRBORNE = 10`（`10..16`）：空中投射物、物理火星、高空阵、蘑菇云本体、符雨光束与空爆粒子。
    4. `SCREEN_VFX_CANVAS_LAYER = 50`：主视口顶层 `ScreenVFXLayer` `CanvasLayer`（调试 HUD 置于 `layer = 60` 防冲击帧遮挡）。
  - **唯一测试道场铁律（`common/arena/vfx_arena.tscn`）**：所有新技能**必须**统一注册到 `vfx_arena.tscn` 进行预览与截帧（内置唯一 `Camera2D`、`WorldEnvironment` Glow、`CanvasModulate`、4 靶 `y_sort` 木桩阵列、多技能并发与键鼠双模 HUD：`[1/2/3/4/5]` 切技能、`[Space/左键]` 释放、`[Tab]` 调色板、`[S]` 种子、`[R]` 清理复位）；**严禁为单个技能从零自建独立测试背景、地面与相机**。
- **公共预览角色（`common/stage_actor/`）**：`StageKnightCaster` 与 `StageTargetDummy`（Layer 3）专供 `vfx_arena.tscn` 复用调试，正式导出时随 `common/arena/` 一并剔除。

### 3.2 `effects/great_fireball/` 豪火球之术（GPU 数据驱动元素投射物样板）
- **逻辑侧（主世界）**：`GreatFireball`（`Area2D`，`layer=2, mask=5`）、`GreatFireballImpact` 辅助类与 `ForgingSpark`（`CharacterBody2D`，`layer=0, mask=1`）。对外信号：`exploded(hit_position, hit_target)`、`hit_cue_requested(cue: VFXHitCue)`（直连 `VFXStageDirector`）、`bounced(bounce_pos, normal)`。
- **视觉侧（`PixelVFXLayer.VFXRoot`）**：`GreatFireballVisual` 与 `ForgingSparkVisual` 严格拆分 `ColorLayer`（Soft 32 阶柔透烟雾 + Mix 主体，`hdr_scale=1.0`）与 `LightLayer`（`blend_add` 高温核心/命中闪光 + 3 组同种子 `twin_of` Light Twin 粒子 / `SparkLightOverlay`），按 4 步防拉丝顺序激活。
- **契约与可扩展性**：接入 `VFXTiming`（`great_fireball_timing.tres`）、全链路 `VFXSeed`（逻辑 RNG + Shader `seed_offset` + 8 组锁种子粒子）、`VfxPalette` 数据驱动换肤（零硬编码 RGB、动态 `ramp_steps`、元素重力/湍流覆盖，支持火/水及后续雷/光/毒等 `.tres` 零代码切换，传 `null` 复原默认防串色）；可选支持 2.5D 落点 `target_pos` 与虚拟地面 `ground_y`（爆裂底部按 `VfxSpace.GROUND_Y_SCALE` 椭圆贴地裁剪，火星在落点深度平面弹跳）；兼容 `VFXPool.spawn_paired` 复用与经典 2D 侧视碰撞。

### 3.3 `effects/explosion/` 爆裂魔法
- **逻辑 / Color / Light / 后处理分离与复用**：逻辑侧 `ExplosionLogic`（`DamageArea` + 中性双 `PointLight2D` 按 `VfxSpace.ground_scale()` 缩放 + 主视口 `ScreenVFXLayer`）、视觉侧 `ExplosionVisual`（严格按 `VfxSpace` 排布地面 `-10..-6` / 空中 `10..16` 与 `0.5` 透视枢轴，含 Color/Soft/Light 分层与同种子 `twin_of`）。
- **契约与扩展**：由 `VFXTiming`（`explosion_timing.tres`）驱动四阶段与 `hit_cue_requested`，`VFXSeed` 锁定全链路随机性，`VfxPalette` + `apply_palette()` 驱动全部 Shader/碎岩/粒子/光照与压暗氛围（零硬编码 RGB、禁裸 `TIME`）；`magic_circle.gdshader` 预留 `use_custom_mask` 黑白贴图槽，`explosion_cloud_field.gdshaderinc` 实现连续翻卷云团与延迟外向内冷却。

### 3.4 `effects/talisman_array/` 镇妖符阵
- **逻辑 / 三层视觉 / 后处理分离**：逻辑侧 `TalismanArrayLogic`（胶囊伤害区按 `VfxSpace.GROUND_Y_SCALE` 对齐、`FormationLight` 锁定 `VfxSpace.GROUND_SCALE`、`ScreenVFXLayer` 对齐 `layer=50`）；视觉侧 `TalismanArrayVisual`（`ColorLayer`/`SoftLayer`/`LightLayer` 归 `0`，子节点分入 `Z_GROUND_DECAL` `-10..-6`、`Z_ENTITY_YSORT` `0..5`、`Z_AIRBORNE` `10..13`）与 `TalismanCardField`（68 雨符 + 1 主镇符 + 69 微涟漪 `MultiMesh`，椭圆半轴派生自 `VfxSpace.GROUND_Y_SCALE`）。
- **契约与扩展**：接入 `VFXTiming`（`talisman_array_timing.tres`）、`VFXSeed` 与 `VfxPalette`（`talisman_array_palette.tres`），冷色系自动切换冰蓝闪光与 `&"ice"` 受击染色。

### 3.5 `effects/flying_swords/` 六柄飞剑
- **逻辑 / 离屏视觉 / 后处理分离**：逻辑侧 `FlyingSwordsLogic`（Layer 3 椭圆过滤 `HitArea`、`CasterAuraLight`/`ImpactLight` 锁定 `VfxSpace.GROUND_SCALE`、`ScreenVFXLayer` 终结白闪折射波）；视觉侧 `FlyingSwordsVisual` 与 6 个 10 态 `FlyingSwordUnit`（规则 34px 圆弧扇形、Fisher-Yates 洗牌出剑序与随机贝塞尔弧线、竖直 `-90°` 悬停、`RETURN_AIM` 偏转停顿归位、12 点解析采样双层拖尾、2.5D 地面阴影、8 组锁种子孪生粒子）。
- **契约与扩展**：接入 `VFXTiming`（`flying_swords_timing.tres`，6 锚点含第 6 剑重顿帧/震屏）、`VFXSeed` 全链路确定性与 `VfxPalette`（`flying_swords_palette.tres`）数据驱动换肤；主体 `3.40s`（含 Bayer 溶解），`3.55s` 完整清空轨迹与粒子后回池。

### 3.6 `effects/spirit_chains/` 锁天灵链
- **逻辑 / 三层视觉 / 后处理分离**：逻辑侧 `SpiritChainsLogic`（`DamageArea` Layer 3、`GroundLight` 锁定 `VfxSpace.GROUND_SCALE`、`CoreLight` 与主视口 `ScreenVFXLayer` 2 真实帧冲击帧/白闪/折射波）；视觉侧 `SpiritChainsVisual`、`SpiritChainsLayout` 与 7 条 `ChainUnit`（3 地面封印裂隙 + 4 高空竖直微倾空间涟漪，0.20s 先地缚后天锁错峰 X 交错穿刺，锁死衰减弦振与前景 `9px/1.0`/后景 `7px/0.62` 包裹层级，阶段 4 中心撕裂 Bayer 消散并沿链 `emit_particle()` 爆出重力断链碎块与 `twin_of` 火星）。
- **契约与扩展**：接入 `VFXTiming`（`spirit_chains_timing.tres`，总时长 `3.15s` 含 9 锚点）、`VFXSeed` 全链路确定性与 `VfxPalette`（`spirit_chains_palette.tres`，6 阶玄金 `Constant` 色板，切 `Water` 自然转为寒冰锁链）；全部脚本单文件 ≤ 250 行。

## 4. 核心流程

### 4.1 配对出池与跨视口同步流
```text
vfx_arena.gd -> VFXPool.spawn_paired(logic, visual, pos, dir, params)
  ├── _acquire(visual, vfx_root)   # 休眠态传入 data["visual"]
  └── _acquire(logic, world_root)  # GreatFireball.activate_from_pool(data)
        ├── _begin_launch_sequence()  # 归位 + 重置缩放/半径/状态
        ├── _bind_visual_sync()       # RemoteTransform2D 绑定视觉节点 + force_update_cache()
        ├── _visual.activate_from_pool() # 4 步防拉丝唤醒 Shader 与粒子
        └── set_deferred 启用碰撞 + call_deferred 开启 PointLight2D
```

### 4.2 豪火球生命周期状态机
```text
[LAUNCHING 0~0.20s] 嘴部锁喷 + 半径 6->16
  -> [FLYING] 0.20~0.29s 火流断离，纯椭圆飞行
       ├─ 超时(5.0s) / 超距(maxf(960, viewport_w+160)) -> [DESPAWNING] 静默收尾 -> pool_finished
       └─ body_entered / area_entered -> [EXPLODING]
            ├── 退回表面外侧 2.5px，归零 rotation = 0.0
            ├── 64 条 Layer 1 射线采样 occlusion_dists[64] -> _visual.trigger_explosion()
            ├── call_deferred("_spawn_forging_sparks") 生成 4~6 颗火星（±72° 扇形）
            └── 阶梯式爆闪衰减 -> 等待 max(explode_duration, 粒子寿命)+0.12s -> pool_finished
```

### 4.3 切图清理流
```text
vfx_root / world_root 触发 tree_exiting
  -> VFXPool._on_registered_root_exiting() -> 清空引用 -> _purge_for_root() 剔除子树节点并清理空桶
```

## 5. 关键设计决策、移植清单与验证

| # | 决策 | 原因（Why） | 红线 |
| :--- | :--- | :--- | :--- |
| 1 | 全局相机同步 `SubViewport` | 消除旋转/缩放粒子的斜像素且不裁切跨屏长拖尾 | 跨屏特效禁塞小局部画布 |
| 2 | 逻辑与视觉分离 | `PointLight2D` 与物理 `World2D` 无法跨 `SubViewport` | 禁将碰撞体/光源放入 `PixelVFXLayer` |
| 3 | `PRESET_TOP_LEFT` + 偶数 `ceil` + `1:1` 居中 | 兼容 `expand` 宽屏且消除奇数尺寸半像素抖动 | 禁改回 `Full Rect` 或去 `w += w & 1` |
| 4 | `register_as_default_pool_root` 开关 | 双层 `PixelVFXLayer` 共存时避免抢注默认池根 | 副层必须设为 `false` |
| 5 | 鸭子类型对象池 + 常驻场景树 | 零继承耦合、避免高频 `add_child`/`remove_child` | 禁强加基类或改为 `remove_child` |
| 6 | 视觉出池严格 4 步顺序 | 防止 `local_coords = false` 粒子从旧点拉丝 | 禁在归位前 `restart()` 粒子 |
| 7 | 爆炸归零 `rotation = 0.0` + 64 向射线 | 让 Shader `atan` 与世界射线角度 `1:1` 对齐防穿墙 | 禁在未归零旋转下采样遮挡 |
| 8 | `call_deferred` + 浮点倒计时 | 避免物理回调报错与 `await` 协程悬空 | 禁在物理回调同步造物理体 |
| 9 | `ScreenVFXLayer` 主视口 `layer = 50` 显式隐藏 | `hint_screen_texture` 仅采样当前视口；`CanvasLayer.visible` 不受父 `Node2D` 联动 | 禁放入离屏 `SubViewport` 或漏调 `reset_immediate()` |
| 10 | `VFXStageDirector` 鸭子类型信号 + 真实挂钟顿帧 | 解耦跨项目舞台控制，杜绝 `Engine.time_scale` 极小导致协程卡死 | 禁新增多余 Autoload 或用 `create_timer` 计顿帧 |
| 11 | GPU-First 拒运行时 CPU 光栅化与多独立视口 | CPU `LIVE` 逐像素慢 ~21 倍且失 HDR；每实例 `SubViewport` 帧缓冲开销暴涨 | 禁引入每帧 `Image.set_pixel` 主力引擎；跨屏特效禁塞小画布 |
| 12 | Color / Soft / Light 三层材质 + Light Twin | 区分硬边像素、32 阶柔透烟雾与加法光晕，杜绝棋盘格假烟与色带 | 烟尘禁走 1-bit 硬抖动；Light 层慎防 HDR 过曝洗白 |
| 13 | 显式 `anim_time` + `VFXSeed` 确定性 | 顿帧时 Shader 严格定格，同 `seed`/`take` 联系表 100% 可复现 | 新/重构 Shader 禁读裸 `TIME`；粒子必开 `use_fixed_seed` |
| 14 | `VFXTiming` 时序解耦 + `common/arena/` & `stage_actor/` 隔离 | 统一前摇/命中/后摇锚点与调试舞台/角色，音频禁入离屏视口 | 导出游戏时剔除 `common/arena/` 与 `common/stage_actor/`；`AudioStreamPlayer2D` 留主世界 |
| 15 | `VfxPalette` 数据驱动换肤与鸭子类型 `apply_palette()` | 替换单个 `.tres` 即可切换元素色阶、光感、HDR 与粒子重力/湍流，保持零继承 | **严禁在技能 Shader 中写死 RGB**；`apply_palette(null)` 须复原默认防池串色 |
| 16 | `VfxSpace` 唯一 2.5D 标准 + 单一 `vfx_arena.tscn` 试炼场 | 统一 `0.5` 地面压扁、40% 地面纵深（`HORIZON_Y=162`）与 4 层深度，彻底消除多套测试舞台漂移与同屏层级错乱 | **严禁**写死地面压扁比或为单技能自建测试背景与相机 |

- **跨项目移植（不复制 `project.godot`）**：复制目标切片与 `common/`（**剔除 `common/arena/` 与 `common/stage_actor/`**）→ 注册 Autoload `VFXPool = res://common/vfx_pool.gd` → 重开工程重建 UID → 对齐物理层（`GreatFireball`: layer=2/mask=5/遮挡查 1；`ForgingSpark`: layer=0/mask=1）→ 确保场景有适当暗背景。
- **验证与视觉自检命令（PowerShell 5.1）**：
  - 常规 / Vulkan 校验：`powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan`（新/重构切片加 `-StrictLint`）
  - 多帧联系表截帧：`powershell -ExecutionPolicy Bypass -File tools\render_sheet.ps1 -Scene res://common/arena/vfx_arena.tscn -TriggerFrame 2 -TriggerMethod demo_cast_<name> -Duration 2.0 -Frames 12 -Zoom 2`
  - 开发工艺规范：开工前必读 `.agents/skills/vfx-craft/SKILL.md`（`Draft -> Render -> Look -> Refine`）。
