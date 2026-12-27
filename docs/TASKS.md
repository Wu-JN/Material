# TASKS.md — 短期动态记忆与待办清单

> 高频动态看板（严格控制在 100 行以内，仅保留当前待办与最近 3 条已完成项；同步与提醒约束见 `.agents/rules/docs-sync.md`）。

## 1. 当前阶段与环境基线

- **最后更新**：`2026-12-27`
- **当前阶段**：已完成垂直切片 `effects/spirit_chains/` 开发与 3 轮视觉打磨（锁天灵链：3 地缚 + 4 天锁错峰 X 交错穿刺、O/I 交替像素锁链与零 `atan()` 无缝涟漪、8 向星芒与沿链崩碎爆裂，已接入 `vfx_arena.tscn` `[5] Chains`）。
- **验证环境**：
  - Godot：`D:\Antigrivaty\Godot_v4.8\Godot_v4.8-stable_win64_console.exe`（`v4.8.stable` Forward+；`verify.ps1` 默认仍为 `E:\...`，调用时传 `-GodotPath`）
  - 渲染后端：Vulkan 1.4 Forward+（AMD Radeon RX 6650 XT）
  - 本地 Shell：Windows PowerShell 5.1（禁用 `&&` / `||`，统一用 `;` 并检查 `$LASTEXITCODE`）
- **Git 状态**：分支 `main`，远端 `https://github.com/Wu-JN/Material.git`（同步 `origin/main`）。

## 2. 已完成项 `[x]`

- [x] 新增并调优垂直切片 `effects/spirit_chains/`（锁天灵链：`3.15s` 四阶段 GPU 像素演出、5 份零外部贴图 Mix/Add 程序化 Shader、7 条 `ChainUnit` 衰减弦振与前后囚笼层级、零 `atan()` 无缝涟漪与 8 向星芒、沿链重力断链碎块与 `twin_of` 火星、全脚本 ≤250 行，接入 `vfx_arena.tscn` `[5] Chains`）。
- [x] 新增并调优垂直切片 `effects/flying_swords/`（六柄飞剑：`3.40s` 主体 + `0.15s` 收束、7 份零外部贴图 Mix/Add 程序化 Shader、10 态 `FlyingSwordUnit` 确定性状态机、规则 34px 圆弧扇形、多种子 Fisher-Yates 随机贝塞尔弧线、竖直 `-90°` 悬停、`RETURN_AIM` 偏转停顿归位、第 6 剑终结顿帧/折射冲击环，接入 `vfx_arena.tscn` `[4] Swords`）。
- [x] 新增并调优垂直切片 `effects/talisman_array/`（镇妖符阵：四阶段 2.5D GPU 像素演出、68 雨符 + 1 主镇符 + 69 地面微涟漪 `MultiMesh`、`RainStreaksLight` 精简至 28 道 `1×12` 灵气细线、接入 `VfxSpace` / `VFXTiming` / `VFXSeed` / `VfxPalette` 与公用试炼场 `vfx_arena.tscn`）。

## 3. 当前待办 `[ ]`

- [ ] **阶段 4 — 扩展预留与新切片**：按需新增元素球调色板预设（雷球/光球/毒球等 `.tres` 接入 `common/arena/vfx_arena.gd`）、落地 `HitSparkVFX` 标准化 `.tscn` 或首个 `BAKED`（`AnimatedSprite2D`/`SpriteFrames`）高频小特效样板，以及后续 `effects/<new_effect>/` 新切片。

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
- [ ] 接入 `VfxSpace`（`GROUND_Y_SCALE=0.5` 与 4 层深度 `Z_GROUND_DECAL`/`Z_ENTITY_YSORT`/`Z_AIRBORNE`/`SCREEN_VFX_CANVAS_LAYER`）、`VfxPalette` + `apply_palette(palette)`、`VFXSeed`（`use_fixed_seed=true`）、`VFXTiming`/`VFXHitCue` 与 `VFXPool` 标准 `params` 契约
- [ ] 统一注册到 `common/arena/vfx_arena.tscn`（`vfx_arena.gd`）及 `demo_cast_<name>()` 截帧入口，**严禁**新建独立 `demo_stage.tscn`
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
