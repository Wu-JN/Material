---
name: vfx-craft
description: "Godot 4.8 Forward+ GPU 像素风特效开发、三层渲染、打击感时序编排与联系表视觉自检工作流。开发或重构任何 effects/<name>/ 特效切片时必须遵循。"
---

# vfx-craft — Godot 4.8 Forward+ GPU 像素特效工艺指南

本技能沉淀本项目专属的 **GPU-First 像素特效开发与视觉自检规范**。开发或重构任何 `effects/<name>/` 切片前，请逐项核对以下铁律，**防止遗漏公共基础设施与预留扩展位**。

---

## 0. 开工必查清单（避免遗忘）

1. **管线定位**：主力坚定走 **Godot 4.8 Forward+ GPU Shader + `GPUParticles2D` + `ScreenVFXLayer` 屏幕后处理**；**严禁**引入 CPU 逐像素软件光栅化（`Image.set_pixel` 每帧上传纹理）。
2. **Shader 复用与显式时钟**：自定义像素 Shader 优先 `#include "res://common/pixel_vfx.gdshaderinc"`（直接复用 `pvfx_imod` / `pvfx_snap_uv` / `pvfx_step_time` / `pvfx_hash*` / `pvfx_fbm3` / `pvfx_smin` / `pvfx_bayer4` / `pvfx_soft_alpha` / `pvfx_sample_ramp` / `pvfx_snap_palette`）；**严禁读取裸 `TIME`**，统一声明 `uniform float anim_time = 0.0;` 并由 GDScript 驱动。
3. **Color / Soft / Light 三层材质分离**：
   - **Color 层**：`common/pixel_dither.gdshader`（`translucent = false`，4×4 Bayer 1-bit 硬裁 + 可选色板吸附）。
   - **Soft 层**：`common/pixel_dither.gdshader`（`translucent = true`，32 阶 Bayer 柔透，专治烟雾/尘土/雾气棋盘格与色带）。
   - **Light 层**：`common/pixel_light.gdshader`（`blend_add`，叠在 Color 之上；需要跟粒子的光晕使用同种子 Light Twin 并在节点上设元数据 `twin_of`）。
4. **色板与随机种子契约**：
   - 新建或重构技能**必须通过 `VfxPalette`（`res://common/vfx_palette.gd`）+ `apply_palette(palette)` 驱动配色、光感、HDR 泛光与可选元素手感**（示例预设 `common/palettes/palette_fire.tres` / `palette_water.tres`），**严禁在技能 Shader 中写死 RGB 色值**；`apply_palette(null)` 须安全回退默认表现防止对象池复用串色。
   - 可通过 `VFXPalettes.to_vfx_palette()` 将 22 组内置预设快速转为 `VfxPalette`；所有 `GPUParticles2D` 强制开启 `use_fixed_seed = true` 并调用 `VFXSeed.apply_particle_seeds()`（同 `seed` / `take` 100% 复现）。
5. **Act Timing 打击感时序**：新建 `VFXTiming`（`res://common/vfx_timing.gd`）+ `VFXHitCue`（`res://common/vfx_hit_cue.gd`）作为唯一时间真源，发射 `hit_cue_requested` 对接 `VFXStageDirector.trigger_hit_cue()`（真实挂钟防卡死顿帧 + 整数震屏）。
6. **唯一 2.5D 空间标准与公用试炼场（硬性规范）**：
   - 所有地面压扁比例、地平线基准、活动边界与 4 层深度**必须**引用 `VfxSpace`（`res://common/vfx_space.gd`）：`GROUND_Y_SCALE = 0.5`、`HORIZON_Y = 162.0`（地面纵深约 40%）、`ARENA_BOUNDS`、`Z_GROUND_DECAL = -10`、`Z_ENTITY_YSORT = 0`、`Z_AIRBORNE = 10`、`SCREEN_VFX_CANVAS_LAYER = 50`。**严禁**在技能脚本/场景中写死地面压扁比或随意堆叠 `z_index`。
   - 所有新技能**必须**统一注册到 `res://common/arena/vfx_arena.tscn`（内置唯一 `Camera2D` / `WorldEnvironment` Glow / `CanvasModulate` / `y_sort_enabled` 木桩阵列 / 键鼠双模 HUD 工具栏）进行预览与截帧，**严禁为单个技能从零自建独立测试背景、地面与相机**。
   - *移植提示*：`common/arena/` 与 `common/stage_actor/` 仅用于预览调试，导出正式游戏时一并剔除。
7. **预留扩展位核对**：
   - 高频小尺寸反馈特效（受击火花/尘土/星芒）：可预留 `BAKED`（`AnimatedSprite2D` + `.res` `SpriteFrames` + `Nearest` + `offset=-pivot` + 鸭子类型入池协议）接入 `VFXPool.spawn_visual()`。
   - 双层深度包裹特效（远半环在角色后 / 近半环在角色前）：配置副 `PixelVFXLayer`（`register_as_default_pool_root = false`）并传 `params["target_parent"]`。
   - 音效相位同步：在 `VFXHitCue.tag` 保留语义标识（`&"cast"` / `&"hit"` / `&"detonate"`）；`AudioStreamPlayer2D` 必须放在主世界，**禁放入离屏 `SubViewport`**。
   - 复合招式编排（`Chain`）与通用原语 Shader（`arc` / `ring` / `fog` / `bolt`）：按需沉淀，勿提前堆积未用资产。

---

## 1. 像素特效质量标尺（The GPU Pixel Bar）

1. **线、环、光优先于色块**：多用 1px 亮边、高速拉伸拖尾、白黄高温核心与暗调边缘，避免大面积平涂饱和色。
2. **克制而立体的光影**：主世界 `PointLight2D` 照亮地面与墙体，离屏 Light 层保持适中 `light_strength`（`0.2 ~ 0.8` 常用），白核只留给最热 1~2 阶，防止 HDR Glow 过曝洗白。
3. **柔透烟尘**：烟雾/蒸汽/尘土一律走 **Soft 层**（`translucent = true`），禁用 1-bit 棋盘格硬抖动做大团烟雾。
4. **有重量的四段编排**：前摇聚能（`windup`）→ 1~2 帧白/黑白英雄帧 + 真实挂钟顿帧 → 爆发与二次物理运动（弹跳火星/碎屑/浓烟）→ 干净衰减（One-shot 末帧必须完全清空）。
5. **1x 清晰可读**：唯一视觉焦点、无内部麻点噪点、纵深明确、单脚本控制在 **≤ 500 行**。

---

## 2. 四步闭环工艺流（`Draft -> Render -> Look -> Refine`）

### Step 1: Draft（起草）
- 用一句话明确美术方向、配色预设（`VFXPalettes`）、总时长与关键打击锚点（`VFXTiming`）。
- 创建 `effects/<name>/`（只放生产资产与 `README.md`：逻辑/视觉分离、引用 `VfxSpace` 常数与 4 层深度、4 步防拉丝激活、标准 `VFXPool` `params` 契约），并将新技能注册到 `res://common/arena/vfx_arena.tscn`（`vfx_arena.gd`）与对应无参 `demo_cast_<name>()` 截帧入口。

### Step 2: Render（Vulkan 联系表截帧）
```powershell
powershell -ExecutionPolicy Bypass -File tools\render_sheet.ps1 `
  -Scene res://common/arena/vfx_arena.tscn `
  -TriggerFrame 2 -TriggerMethod demo_cast_<name> `
  -Out records/arena/<name>.png `
  -Duration 2.0 -Frames 12 -Zoom 2
```
需要检查 1x 像素细节时追加 `-Crop x,y,w,h` 与 `-Zoom 4`；需要触发特定演示动作时使用 `-TriggerFrame` 与 `-TriggerMethod`。

### Step 3: Look（审图诊断）
用 `read_file` 直接打开 `records/<name>/contact.png`，像苛刻的像素美术师一样逐格检查：
- 剪影是否清晰（1x 是否糊成一团）？
- 前摇→英雄帧→爆发→消散的节奏是否干脆？
- 末帧是否彻底干净无残留？
- 有无粒子拉丝、棋盘格假烟、HDR 过曝洗白、斜像素或穿墙？

### Step 4: Refine（迭代打磨，至少 3 轮）
每一轮只抓**最刺眼的 1~2 个问题**修正后重渲染对比，直到满意；最后执行严检并清理临时截图目录：
```powershell
powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan -StrictLint
Remove-Item -Recurse -Force records
```

---

## 3. 常见视觉病灶与 GPU 处方表

| 症状 | 常见根因 | 处方 |
| :--- | :--- | :--- |
| 1x 下糊成一团 | 色阶过多、缺少主次轮廓 | 精简到 4~6 色阶，强化 1px 亮边与单一视觉焦点 |
| 图形内部碎麻点 | 噪声阈值过高或小图形叠高频噪声 | 降低噪声权重，先量化再映射色阶，小形状禁叠噪声 |
| 飘忽、没打击感 | 缺少前摇/英雄帧/顿帧或缓动太平 | 用 `outQuart`/`outExpo` 快进慢出，加 1~2 帧白闪/冲击帧 + `VFXHitCue` 顿帧 |
| 烟雾呈棋盘格 | 用了 1-bit `dither_discard` 渲染大面积烟雾 | 切到 `pixel_dither.gdshader` 并设 `translucent = true`（32 阶 Bayer 柔透） |
| 画面过曝洗白 | Light 层与 HDR Glow 叠加过猛 | 压低 `light_strength` 与非核心色 HDR 权重，仅最高 1~2 阶 > 1.0 |
| 复用时首帧拉丝 | `local_coords = false` 粒子在归位前 `restart()` | 严格执行「归位缩放 → 重置 uniform → 恢复显示 → `restart()`」4 步顺序 |
| 顿帧期间火焰还在动 | Shader 读取了内置 `TIME` | 改用 `uniform float anim_time` 并由 GDScript 累计 `delta`（自动随 `time_scale` 冻结） |
| Light Twin 与主粒子错位 | 两侧随机抽取顺序或参数不一致 | 保持完全相同 `process_material` 参数，并设 `twin_of` 元数据锁定同一子种子 |
| 收尾突然消失 | 粒子寿命或 Shader 淡出短于/长于回收时机 | 末段缩放/Bayer 抖动淡出，回收延迟对齐 `max(duration, lifetime / speed_scale) + margin` |

---

## 4. Godot 4.8 Forward+ GPU 避坑清单

1. **负整数取模**：GLSL `%` 对负数可能结果异常，统一调用 `pvfx_imod(a, b)`。
2. **Turbulence 过强吃速度**：`GPUParticles2D` 湍流 `influence` 建议保持 `0.005 ~ 0.03`，过高会把初速度刹停。
3. **阻尼校准**：Godot 的 `damping_as_friction` 是二次阻力 `dv/dt = -0.05 * damping * v²`，与线性空气阻力体感不同，需按初速实测微调。
4. **视口边界红线**：`PointLight2D`、碰撞体、`AudioStreamPlayer2D` 留在主世界；`ScreenVFXLayer` 挂载在主视口 `layer = 50` 且复位必调 `reset_immediate()`；`SubViewport` 强制 `MSAA_DISABLED` 与 `Nearest`。
5. **标准 `VFXPool` `params` 键**：`seed` / `take` / `palette_preset` / `palette` / `light_scale` / `flip` / `speed_scale` / `target_parent`。
