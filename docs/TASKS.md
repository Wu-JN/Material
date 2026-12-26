# TASKS.md — 短期动态记忆与待办清单

> 高频动态看板（严格控制在 100 行以内，仅保留当前待办与最近 3 条已完成项；同步与提醒约束见 `.agents/rules/docs-sync.md`）。

## 1. 当前阶段与环境基线

- **最后更新**：`2026-12-26`
- **当前阶段**：已完成 `common/` 通用屏幕后处理/舞台导演器升级与 `effects/explosion/`（爆裂魔法）垂直切片并全量通过 Vulkan 验证。
- **验证环境**：
  - Godot：`E:\Antigrivaty\Godot\Godot_v4.8-stable_win64_console.exe`（`v4.8.stable` Forward+）
  - 渲染后端：Vulkan Forward+（AMD Radeon(TM) Graphics）
  - 本地 Shell：Windows PowerShell 5.1（禁用 `&&` / `||`，统一用 `;` 并检查 `$LASTEXITCODE`）
- **Git 状态**：分支 `main`，远端 `https://github.com/Wu-JN/Material.git`（本次重构未自动提交/推送）。

## 2. 已完成项 `[x]`

- [x] 自动化校验工具 `tools/verify.ps1`（含 `tools/.gdignore`）及模块文档 `common/README.md`、`effects/great_fireball/README.md`。
- [x] 垂直切片与 Agent 治理/记忆分层重构：新建 `effects/` 迁入 `great_fireball/`（保留全部 `uid://`），建立 `.agents/rules/`（`gdscript.md` + `docs-sync.md`）与 `docs/`（`ARCHITECTURE.md` + `TASKS.md` + `CHANGELOG.md`）支持通用像素资产（含贴图/精灵表），精简 `AGENTS.md`、更新 `.gitignore` 与 `tools/verify.ps1`。
- [x] 新增 `common/` 可复用模块（`ScreenVFXLayer` + `impact_frame.gdshader` / `shockwave.gdshader` + `VFXStageDirector`）与 `effects/explosion/` 爆裂魔法垂直切片（4 阶段 5.5s 演出、3 个程序化 Shader、常驻 `VFXPool` 1 实例复用、冲击帧打断兜底与 `demo_stage`），通过 `tools\verify.ps1 -Vulkan` 与端到端 Vulkan 实测。

## 3. 当前待办 `[ ]`

- [ ] 如需同步远端仓库，由用户在确认工作区改动后执行 `git commit` 与 `git push`。
- [ ] （可选）基于 `common/hit_spark_vfx.gd` 制作标准受击火花 `.tscn` 并在下一技能中落地。
- [ ] **技术债观察项（>300 行）**：`effects/great_fireball/great_fireball.gd` 当前 552 行超出 300 行建议线（本轮纯结构重构未改动逻辑），后续扩展功能时再按需拆分物理遮挡采样或状态机逻辑。
- [ ] 规划下一特效垂直切片（放在 `effects/<new_effect>/`）；若出现人物/动作/背景需求，新增与 `effects/` 同级的领域目录。

## 4. 已知踩坑速查

1. **Autoload 与 `class_name` 冲突**：`common/vfx_pool.gd` 已注册为 `VFXPool`，绝不可声明 `class_name VFXPool`。
2. **`--script` 编译顺序**：`--script` 在 Autoload 注入前编译；临时校验脚本不得顶层 `preload()` 引用 `VFXPool`，应在 `_initialize()` 动态 `load()` 并从 `root.get_node_or_null(^"VFXPool")` 获取。
3. **物理回调内增删物理体**：在 `_on_body_entered` 直接生成 `CharacterBody2D` 会报 `flushing queries`，必须用 `call_deferred`。
4. **预热触发 `auto_launch`**：`prewarm()` 会执行 `_ready()`，业务脚本需判 `not get_meta(&"_pool_managed", false)`。
5. **世界坐标粒子复用拉丝**：`local_coords = false` 粒子复用必按「归位缩放 → 重置 Shader uniform → 恢复显示/处理 → `restart()`」4 步执行。
6. **复用节点信号重复连接**：对象池 LIFO 返回旧节点，连接信号前必判 `if not node.sig.is_connected(cb):`。
7. **Headless `ResourceSaver.save()` 丢 `uid://`**：移动/改名必须连带 `.uid` 并用文本替换 `.tscn` 内 `path="..."`。
8. **移动脚本后首次 `--import` 缓存报错**：移动含 `class_name` 或 Autoload 脚本后首次 `--import` 会先读旧缓存报未找到，待缓存重建后第二次 `--import` 即零报错。
9. **PowerShell 5.1 语法**：禁用 `&&` / `||`，统一用 `;` 并检查 `$LASTEXITCODE`；`.ps1` 保持纯 ASCII 避免编码异常。
10. **顶层后处理与首次出池信号**：`CanvasLayer.visible` 不受父 `Node2D` 联动（必须显式隐藏）；`hint_screen_texture` 仅采样所在视口（禁放进 `PixelVFXLayer` 离屏 `SubViewport`）；`spawn_paired()` 内首帧发出的阶段信号在外部连接前触发，首次绑定需防漏接并补同步一次。

## 5. 新垂直切片待办模板（复制使用）

```markdown
### [ ] <领域>/<切片名>（例：`effects/water_dragon` 或 `characters/hero`）
- [ ] 创建目录 `<domain>/<slice>/`（特效归入 `effects/`；人物/动作/背景建同级领域目录）
- [ ] 逻辑与视觉分离（碰撞/光源留主世界，防斜像素视觉如 Shader/粒子/贴图/`_draw()` 入 `PixelVFXLayer`，所有贴图锁定 `Nearest`）
- [ ] GDScript 2.0 全量静态类型，单脚本控制在 ≤300 行，遵守 `.agents/rules/gdscript.md`
- [ ] 切片内 `.gd` 用 `./` 相对路径，公共依赖用 `res://common/`，保留全部 `.uid`
- [ ] 接入 `VFXPool` 鸭子类型协议 + 信号 `is_connected` 判重 + 4 步防拉丝出池
- [ ] 配套 `demo_stage.tscn/.gd` 与模块 `README.md`
- [ ] 运行 `tools\verify.ps1 -Vulkan` 零报错通过，无临时验证文件残留
- [ ] 完成后按 `.agents/rules/docs-sync.md` 提醒更新 `docs/TASKS.md` / `docs/CHANGELOG.md`（按模板新增常规切片不触发 `docs/ARCHITECTURE.md` 更新，除非新增顶层领域或变更跨模块契约）
```

## 6. 会话接手与收尾步骤

1. **接手**：先读 `docs/ARCHITECTURE.md` + 本文件 `docs/TASKS.md`，再按需读目标模块 `README.md` 与源码。
2. **执行**：遵守 `AGENTS.md` 与 `.agents/rules/gdscript.md`，不动 `.git/` / `.godot/`，保留 `uid://`。
3. **验证**：运行 `powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan`，确认退出码 `0` 且无临时脚本残留。
4. **收尾**：严格遵守 `.agents/rules/docs-sync.md`，未经明确同意不擅自修改 `docs/TASKS.md`、`docs/ARCHITECTURE.md` 或 `docs/CHANGELOG.md`，仅在满足分级条件时于回复末尾附带简短提醒。
