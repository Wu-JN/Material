# AGENTS.md — AI 协作协议

本仓库为 **100% AI 接力开发** 的 Godot 4.8 像素风特效素材库。请严格遵守以下极简工作流：

## 1. 会话启动（必做）
1. 先读取根目录 `ARCHITECTURE.md`（长期静态记忆：目录、UID 索引、模块契约、设计决策）与 `TASKS.md`（短期动态记忆：进度、待办、踩坑、续传步骤）。
2. 仅按需读取本次任务涉及的模块文件及其模块 `README.md`（如 `common/README.md`、`great_fireball/README.md`），禁止无目的盲扫全仓。

## 2. 开发红线
- 全部设计决策与技术规范以 `ARCHITECTURE.md` 为准（GDScript 2.0 静态类型、保留 `.uid` 与 `uid://`、同目录 `.gd` 用 `./` 相对路径、公共依赖用 `res://common/`、严禁在 `common/vfx_pool.gd` 中声明 `class_name VFXPool`）。
- 本地终端为 **Windows PowerShell 5.1**：禁止使用 `&&` / `||`，统一用 `;` 并检查 `$LASTEXITCODE`。
- 未经用户明确要求，禁止自动执行 `git commit` 或 `git push`。

## 3. 验证标准
- 修改代码、场景、Shader 或路径后，必须运行：
  - 常规检查：`powershell -ExecutionPolicy Bypass -File tools\verify.ps1`
  - 涉及渲染 / Shader / 粒子 / 遮挡 / 对象池时：`powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan`
- 任何临时 `--script` 验证文件使用后必须立即删除，确认工作区无残留。

## 4. 会话收尾（必做）
- 任务结束前增量更新 `TASKS.md`（更新日期、勾选 `[x]`、记录新踩坑、更新待办与下一步接手步骤）。
- 仅当目录结构、公共模块契约、UID 或长期架构决策变更时，才同步更新 `ARCHITECTURE.md`。
