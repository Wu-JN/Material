# TASKS.md — 短期动态记忆与待办清单

> 高频动态看板（严格控制在 100 行以内，仅保留当前待办与最近 3 条已完成项；同步与提醒约束见 `.agents/rules/docs-sync.md`）。

## 1. 当前阶段与环境基线

- **最后更新**：`2026-12-27`
- **当前阶段**：已完成 Phase 1 公共层/治理层升级、`VfxPalette` 数据驱动换肤机制与阶段 3 `effects/great_fireball/` 全量 GPU 重构（接入 `VFXTiming` / `VFXSeed` / `VfxPalette` / `Color-Soft-Light` 分层、升级骑士/稻草标靶舞台并移除砖墙、修复自碰撞误判），全仓通过 `verify.ps1 -Vulkan -StrictLint`（`0 fail, 0 warn`）与联系表审图。
- **验证环境**：
  - Godot：`D:\Antigrivaty\Godot_v4.8\Godot_v4.8-stable_win64_console.exe`（`v4.8.stable` Forward+；`verify.ps1` 默认仍为 `E:\...`，调用时传 `-GodotPath`）
  - 渲染后端：Vulkan 1.4 Forward+（AMD Radeon RX 6650 XT）
  - 本地 Shell：Windows PowerShell 5.1（禁用 `&&` / `||`，统一用 `;` 并检查 `$LASTEXITCODE`）
- **Git 状态**：分支 `main`，远端 `https://github.com/Wu-JN/Material.git`（未自动提交/推送）。

## 2. 已完成项 `[x]`

- [x] Phase 1 架构升级：落地 GPU 公共 Shader 库、Color/Soft/Light 材质、`VFXPalettes`/`VFXSeed`/`VFXTiming`、`VFXPool` 双层 `target_parent` 路由、`common/stage_actor/` 调试骑士与稻草靶标、`render_sheet.ps1`、`vfx_lint.gd`、`vfx-craft` Skill。
- [x] `VfxPalette` 数据驱动换肤增量：新增 `common/vfx_palette.gd`、`common/palettes/palette_fire.tres` & `palette_water.tres`，扩展 `VFXPalettes.to_vfx_palette()`、`VFXPool` 与 `HitSparkVFX` 的 `apply_palette(palette)` 契约（含 `null` 复原防复用串色）。
- [x] 阶段 3 — 重构 `effects/great_fireball/` 并偿还技术债：拆出 `great_fireball_impact.gd`（单脚本全 ≤500 行）、接入 `VFXTiming`/`VFXSeed`/`VfxPalette` 与 `Color`/`Soft`/`Light` 分层（零硬编码 RGB、禁裸 `TIME`）、`demo_stage` 升级骑士/稻草标靶（移除砖墙并修复自碰撞误判）与 `Tab` 火/水热切，通过 `-Vulkan -StrictLint` 与联系表审图。

## 3. 当前待办 `[ ]`

- [ ] 如需同步远端仓库，由用户在确认工作区改动后执行 `git commit` 与 `git push`。
- [ ] **阶段 2 — 重构 `effects/explosion/` 接入新基建（示范样板）**：3 个 Shader 改用 `#include "res://common/pixel_vfx.gdshaderinc"` 去重；`explosion_pillar` 接入 `VFXPalettes` 动态换色；抽离 `VFXTiming` + `VFXHitCue` 并用 `VFXSeed` 锁种子；`demo_stage` 接入 `StageKnightCaster`/`StageTargetDummy`；通过 `render_sheet.ps1` 与 `verify.ps1 -Vulkan -StrictLint`。
- [ ] **阶段 4 — 扩展预留与新切片**：按需新增元素球调色板预设（雷球/光球/毒球等 `.tres` 直接接入 `great_fireball/demo_stage.tscn` 的 `test_palettes`）、落地 `HitSparkVFX` 标准化 `.tscn` 或首个 `BAKED`（`AnimatedSprite2D`/`SpriteFrames`）高频小特效样板，以及后续 `effects/<new_effect>/` 新切片。

## 4. 已知踩坑速查

1. **Autoload 与 `class_name` 冲突**：`common/vfx_pool.gd` 已注册为 `VFXPool`，绝不可声明 `class_name VFXPool`。
2. **`--script` 编译顺序**：`--script` 在 Autoload 注入前编译；临时校验脚本应在 `_initialize()` / `call_deferred` 中动态 `load()`。
3. **物理回调内增删物理体**：`_on_body_entered` 内修改碰撞或造物理体必用 `set_deferred` / `call_deferred`。
4. **预热触发 `auto_launch`**：`prewarm()` 会执行 `_ready()`，业务脚本必判 `not get_meta(&"_pool_managed", false)`。
5. **世界坐标粒子复用拉丝**：`local_coords = false` 粒子必按「归位缩放 → 重置 uniform → 恢复显示 → `restart()`」4 步执行。
6. **复用节点信号重复连接**：连接信号前必判 `if not node.sig.is_connected(cb):`。
7. **Headless `ResourceSaver.save()` 丢 `uid://`**：移动/改名连带 `.uid` 并仅用文本替换 `.tscn` 内 `path="..."`。
8. **移动/新增 `class_name` 后首次 `--import`**：先重建缓存后第二次 `--import` 即零报错。
9. **PowerShell 5.1 与编码**：禁用 `&&` / `||`，统一用 `;`；`.ps1` 保持纯 ASCII；本地 `String(bool)` 会报错，泛型转换用 `str(v)`。
10. **视口边界**：`CanvasLayer.visible` 须显式复位；`hint_screen_texture` / `PointLight2D` / `AudioStreamPlayer2D` 禁放进离屏 `SubViewport`。
11. **Shader 时钟与负整数取模**：特效 Shader 禁读裸 `TIME`（用 `anim_time`）；整数取模统一用 `pvfx_imod(a, b)`。
12. **施法者 `caster` 自碰撞排除**：发射参数 `"caster"` 须传真实角色节点而非关卡根节点，避免 `Area2D` 标靶因 `owner == 关卡根` 被误判为施法者子节点忽略。

## 5. 新垂直切片待办模板（复制使用）

```markdown
### [ ] <领域>/<切片名>（例：`effects/water_dragon`）
- [ ] 开工前先读 `.agents/skills/vfx-craft/SKILL.md`（核对 Color/Soft/Light、色板、种子、时序与预留扩展位）
- [ ] 逻辑与视觉分离（碰撞/光源/音频留主世界，纯视觉入 `PixelVFXLayer`，所有贴图/采样器锁 `Nearest`）
- [ ] Shader `#include "res://common/pixel_vfx.gdshaderinc"` + 显式 `anim_time`（禁裸 `TIME`）；烟尘走 `pixel_dither` `translucent=true`，辉光走 `pixel_light`（粒子光晕设 `twin_of`）
- [ ] 接入 `VfxPalette` + `apply_palette(palette)`（禁 Shader 硬编码 RGB）、`VFXSeed`（`use_fixed_seed=true`）、`VFXTiming`/`VFXHitCue` 与 `VFXPool` 标准 `params` 契约
- [ ] `demo_stage.tscn` 直接复用 `common/stage_actor/stage_knight_caster.tscn` 与 `stage_target_dummy.tscn`（正式导出时一并剔除）
- [ ] GDScript 2.0 全量静态类型，单脚本 ≤500 行，切片内 `.gd` 用 `./` 相对路径，公共依赖用 `res://common/`，保留 `.uid`
- [ ] 按 `Draft -> Render -> Look -> Refine` 执行 `tools\render_sheet.ps1` 审图 ≥3 轮，清理 `records/`
- [ ] 运行 `tools\verify.ps1 -Vulkan -StrictLint` 零报错零警告通过
- [ ] 按 `.agents/rules/docs-sync.md` 提醒更新 `docs/TASKS.md` / `docs/CHANGELOG.md`
```

## 6. 会话接手与收尾步骤

1. **接手**：先读 `docs/ARCHITECTURE.md` + `docs/TASKS.md`，再按需读目标模块 `README.md` 与 `.agents/skills/vfx-craft/SKILL.md`。
2. **执行**：遵守 `AGENTS.md` 与 `.agents/rules/gdscript.md`，不动 `.git/` / `.godot/`，保留 `uid://`。
3. **验证**：运行 `powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan`（新/重构切片加 `-StrictLint`）及联系表截帧审图，确保无临时文件与 `records/` 残留。
4. **收尾**：严格遵守 `.agents/rules/docs-sync.md`，未经明确同意不擅自修改记忆文档。
