# TASKS.md — 短期动态记忆与断点续传清单

> 本文件保存**高频变化**的开发状态、已完成项、待办、近期踩坑与下一轮接手步骤。每次会话收尾前必须增量更新本文件，确保切新对话后零失忆接力。

---

## 1. 当前开发阶段与环境基线

- **最后更新**：`2026-12-26`
- **当前阶段**：架构重构、公共目录归档与 Agent 工程化文档体系已完成，待提交 Git 并准备进入下一特效模块开发。
- **验证环境**：
  - Godot 可执行文件：`E:\Antigrivaty\Godot\Godot_v4.8-stable_win64_console.exe`（`v4.8.stable.official.6b1d9928d`）
  - 渲染后端：Vulkan Forward+（AMD Radeon(TM) Graphics，已实机验证通过）
  - 本地 Shell：Windows PowerShell 5.1（不支持 `&&` / `||`，必须用 `;` 并检查 `$LASTEXITCODE`）
- **Git 状态**：
  - 本地分支：`main`
  - 远端：`https://github.com/Wu-JN/Material.git`
  - 工作区状态：本轮对象池接入、`common/` 统一归档、代码去重及 Agent 文档化改动已整理提交至本地 `main` 分支，待确认/完成与远端 `origin/main` 同步。

---

## 2. 已完成项 `[x]`

- [x] 防斜像素离屏渲染层 `common/pixel_vfx_layer.*`（支持 `Stretch Aspect = expand` 宽屏偶数对齐与 `1:1` 居中、`register_as_default_pool_root`）及局部 Y-Sort 容器 `common/pixel_vfx_wrapper.*`。
- [x] 「豪火球之术」特效 `great_fireball/`：嘴部短暂高压火流 → 快速收束断离 → 椭圆流线飞行 → 碰撞表面法线探测 + 64 向世界射线极坐标遮挡爆裂 → 半球爆炸粒子 + 4~6 颗物理反弹长尾打铁火星（`ForgingSpark`） → 未碰撞静默出屏回收。
- [x] 全局泛型对象池 `VFXPool`（`common/vfx_pool.gd`）与一次性粒子池化模板 `HitSparkVFX`（`common/hit_spark_vfx.gd`）；豪火球与打铁火星已接入对象池，并通过预热、连发复用无拉丝、非池化独立发射及 `queue_free()` 切图清理校验。
- [x] 架构审计与低风险重构：合并原 `autoload/` 与 `vfx/` 至 `common/`；清理 `great_fireball.gd`（`_active_tween`、`_bind_visual_sync`、`_begin_launch_sequence`）、`forging_spark.gd`（`_ensure_visual`、`_reset_spark_light`）、`forging_spark_visual.gd`（`_velocity`）；全量 7 场景与 Vulkan Forward+ 冒烟验证通过。
- [x] AI 100% 开发工程化优化：删除根 `README.md`（保留 `common/README.md` 与 `great_fireball/README.md`），新建 `ARCHITECTURE.md`、`TASKS.md`、`AGENTS.md` 及自动化验证脚本 `tools/verify.ps1`（含 `tools/.gdignore`）。
- [x] 收尾与临时文件清理：确认工作区零 `_verify_*.gd` / `*.tmp` / `*.bak` / `*.log` 残留，全量静态与场景校验通过，并提交至本地 `main` 分支。

---

## 3. 待办清单 `[ ]`

- [ ] 若非交互终端推送因 GitHub HTTPS 凭证受阻，请在本地交互终端执行 `git push -u origin main` 完成远端同步（若已推送成功可勾选关闭）。
- [ ] （可选）基于 `common/hit_spark_vfx.gd` 制作一个可直接复用的标准受击火花 `.tscn` 场景（或在下一个需要受击火花的技能模块中落地验证）。
- [ ] 规划并开发下一个独立像素特效模块（如手里剑、雷切、水龙弹等）：按 `ARCHITECTURE.md` 新建同级 `snake_case` 子目录，原生接入 `PixelVFXLayer` + `VFXPool` + `demo_stage.*`。

---

## 4. 近期踩坑与避坑记录（新会话必读）

1. **Autoload 与 `class_name` 冲突**：`common/vfx_pool.gd` 已注册为 Autoload `VFXPool`，绝不可在脚本内声明 `class_name VFXPool`。
2. **`--script` 校验脚本预编译顺序**：Godot `--script` 在 Autoload 注入场景树前编译；临时校验脚本不得写顶层 `preload()` 或静态引用含 `VFXPool` 的类，应在 `_initialize()` 内动态 `load(...)` 并通过 `root.get_node_or_null(^"VFXPool")` 获取单例。
3. **物理回调内增删物理体报错**：在 `Area2D._on_body_entered` 直接生成 `CharacterBody2D` 会报 `Can't change this state while flushing queries` → 必须用 `call_deferred(&"_spawn_forging_sparks")`。
4. **预热触发 `auto_launch`**：`prewarm()` 会执行 `_ready()` → `VFXPool` 先打 `_pool_managed = true` 并隐藏禁用处理，业务脚本需判断 `elif auto_launch and not get_meta(&"_pool_managed", false):`。
5. **世界坐标粒子复用拉丝**：`local_coords = false` 的 `GPUParticles2D` 复用时，必须严格按「归位重置变换 → 重置动态 Shader uniform → 恢复可见/处理 → `restart()` 粒子」顺序执行。
6. **复用节点信号重复连接**：对象池 LIFO `pop_back()` 会反复返回同一节点，调用方每次连接信号前必须判 `if not node.sig.is_connected(cb):`（否则回调次数随发射轮数叠加）。
7. **Headless `ResourceSaver.save()` 丢失 `uid://`**：非编辑器模式下用脚本重存 `.tscn` 会剥离 `uid://`；移动文件时必须连带 `.uid` 一起移动，并直接文本修改 `.tscn` 中的 `path="..."`（保留 `uid="..."`）。
8. **移动 Autoload 后首次 `--import` 缓存报错**：移动 `vfx_pool.gd` 后第一次 `--import` 会先读旧 `.godot` 缓存报文件未找到，待 `update_scripts_classes` 重建缓存后第二次 `--import` 即零报错（属正常现象）。
9. **Windows PowerShell 5.1 语法限制**：不支持 `&&` / `||`，统一使用 `;` 并检查 `$LASTEXITCODE`；`.ps1` 脚本尽量使用纯 ASCII 字符避免编码异常。

---

## 5. 下一轮 Agent 接手步骤（断点续传）

1. 开工先读 `ARCHITECTURE.md` + `TASKS.md`，再按用户具体请求读取对应子模块文件（如需调参再读该模块的 `README.md`），不要无目的扫描全仓。
2. 改动前对照 `ARCHITECTURE.md` 第 5、6 节确认不违背设计红线（不误改 `great_fireball.gdshader`、64 向遮挡、防拉丝顺序、`uid://`、相对路径 `./`）。
3. 改动后执行 `powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan`，确认退出码 `0`、零 `ERROR:` / `SCRIPT ERROR:`，并删除任何临时验证脚本。
4. 回复用户前增量更新本文件 `TASKS.md`（更新日期、勾选 `[x]`、追加新踩坑、刷新待办与接手步骤）；只有当目录结构、公共契约或长期设计决策变化时才修改 `ARCHITECTURE.md`。
