# AGENTS.md — AI 协作总治理协议

本仓库为 **100% AI 接力开发** 的 Godot 4.8 像素风素材库，采用**「按领域/功能垂直切片 + 外置记忆」**架构。

## 1. 会话启动（必做）
1. 先读取 `docs/ARCHITECTURE.md`（长期静态记忆：目录、UID 索引、模块契约、核心流程与设计决策）与 `docs/TASKS.md`（短期动态记忆：进度、待办、踩坑与新切片模板）；**不要在启动时默认读取 `docs/CHANGELOG.md`**（仅排查历史或获批归档时按需读取）。
2. 仅按需读取本次任务涉及的模块文件与模块 `README.md`（如 `common/README.md`、`effects/great_fireball/README.md`），禁止无目的盲扫全仓。

## 2. 架构与目录约定
- **`common/`**：全局通用系统与基础设施（对象池 `VFXPool`、防斜像素层 `PixelVFXLayer`、局部容器 `PixelVFXWrapper`、通用模板 `HitSparkVFX`、顶层后处理 `ScreenVFXLayer`、舞台导演器 `VFXStageDirector`、2.5D 空间标准 `VfxSpace`、公共 Shader 库 `pixel_vfx.gdshaderinc`、色板 `VFXPalettes` / `VfxPalette`、种子 `VFXSeed`、打击时序 `VFXTiming` / `VFXHitCue`）。
- **`common/arena/`** & **`common/stage_actor/`**：全项目唯一公用 2.5D 试炼场（`vfx_arena.tscn`）、施法者（3D 投影骑士骨架 `StageKnightCaster`）与弹簧稻草靶标（`StageTargetDummy`）。**禁止**为单个技能自建独立测试背景、地面与相机，新技能统一注册至 `vfx_arena.tscn`；**正式导出至游戏工程时将 `common/arena/` 与 `common/stage_actor/` 一并剔除**。
- **`effects/<name>/`**：所有特效模块的垂直切片目录（现含 `effects/great_fireball/`、`effects/explosion/`、`effects/talisman_array/`）；后续新特效一律建在 `effects/` 下，内部只放生产资产与 `README.md`。
- **治理与技能隔离**：`.agents/`（含 `rules/` 与 `skills/vfx-craft/SKILL.md`）与 `docs/` 根目录均放有空文件 `.gdignore`，防止 Godot 编辑器扫描和导入非游戏资源。

## 3. 核心工程规范
- **GDScript 2.0 静态类型**：全量显式类型标注；详细编码、信号与节点引用规范见 `.agents/rules/gdscript.md`（编辑 `*.gd` 时按 `glob` 自动加载）。
- **单文件体积**：单个脚本建议不超过 **500 行**；超限时按职责（逻辑状态 / 辅助采样 / 纯视觉表现）拆分。
- **逻辑与视觉分离（硬性）**：碰撞体（`Area2D` / `CharacterBody2D`）与 `PointLight2D` 留在主世界；需要防斜像素的纯视觉（Shader / `GPUParticles2D` / `Sprite2D` / `_draw()`）进入 `PixelVFXLayer` 离屏 `SubViewport`，通过 `RemoteTransform2D` 或脚本同步；所有贴图与采样器显式锁定 `Nearest`。

## 4. 安全红线
- **严禁触碰** `.git/` 与 `.godot/` 目录；严禁在 Headless 模式下用 `ResourceSaver.save()` 重写 `.tscn`。
- **UID 与路径保护**：移动/改名时连带 `.uid` 并仅以文本替换 `.tscn` 内 `path="..."`（保留 `uid://`）；同切片 `.gd` 用 `./` 相对路径，公共依赖用 `res://common/`；严禁在 `common/vfx_pool.gd` 中声明 `class_name VFXPool`。
- **PowerShell 5.1 终端**：本地 shell 不支持 `&&` / `||`，统一使用 `;` 并检查 `$LASTEXITCODE`。
- **Git 操作**：未经用户明确要求，禁止自动执行 `git commit` 或 `git push`。

## 5. 验证与会话收尾
- 修改代码、场景、Shader 或路径后必须运行：
  - 常规校验：`powershell -ExecutionPolicy Bypass -File tools\verify.ps1`
  - 涉及渲染 / Shader / 粒子 / 遮挡 / 对象池 / 场景路径时：`powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan`
  - 新建或重构切片严检：`powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan -StrictLint`
- 视觉自检（多帧联系表，遵循 `.agents/skills/vfx-craft/SKILL.md` 的 `Draft -> Render -> Look -> Refine` 闭环）：
  - `powershell -ExecutionPolicy Bypass -File tools\render_sheet.ps1 -Scene res://common/arena/vfx_arena.tscn -TriggerFrame 2 -TriggerMethod demo_cast_<name> -Duration 2.0 -Frames 12 -Zoom 2`
- 临时 `--script` 验证文件使用后必须立即删除，并清理临时 `records/` 截图目录，确保工作区无残留。
- 外置记忆文档同步严格遵守 `.agents/rules/docs-sync.md`：**未经用户明确同意，禁止擅自修改** `docs/TASKS.md`、`docs/ARCHITECTURE.md` 或 `docs/CHANGELOG.md`；仅在满足对应分级条件时，于回复末尾附带一句简短更新提醒。
