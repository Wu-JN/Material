# CHANGELOG — 历史变更归档

> 本文件按时间倒序记录重要功能、架构重构与破坏性变更（Keep a Changelog 精简格式）。
> **读取约定**：会话启动时不默认读取，仅在排查历史或获批归档时按需查阅；同步规则见 `.agents/rules/docs-sync.md`。

## [Unreleased]

### Added
- 提升可复用演出基础设施至 `common/`：新增主视口顶层后处理层 `ScreenVFXLayer`（`common/screen_vfx_layer.tscn` / `.gd`，含 `impact_frame.gdshader` 与 `shockwave.gdshader`）及通用舞台导演器 `VFXStageDirector`（`common/vfx_stage_director.gd`，鸭子类型信号协议 + 真实挂钟防卡死顿帧）。
- 新增垂直切片 `effects/explosion/`（惠惠「爆裂魔法」伪 2.5D 四阶段完整演出，总时长 `5.50s`）：逻辑/视觉/后处理三层分离、3 个程序化 Shader（`magic_circle.gdshader` 含 `use_custom_mask` 黑白贴图扩展位、`explosion_pillar.gdshader` 5 阶量化火柱与穹顶、`crater_decal.gdshader` 余温冷却弹坑）、`VFXPool` 常驻 1 实例复用、冲击帧中途打断全量复位、`demo_stage` 测试舞台与模块 `README.md`。
- 建立 `.agents/` Agent 治理层（`rules/gdscript.md`、`rules/docs-sync.md`、空 `.gdignore`）与 `docs/` 外置记忆层（`ARCHITECTURE.md`、`TASKS.md`、`CHANGELOG.md`、空 `.gdignore`）。

### Changed
- 更新 `common/README.md`，补充 `ScreenVFXLayer` 与 `VFXStageDirector` 接入说明。
- 升级仓库为按领域垂直切片架构：新建 `effects/` 父目录并迁入 `great_fireball/`（完整保留全部 `.uid` 与 `uid://`），同步更新 `project.godot` 主场景路径与 `tools/verify.ps1` 切片路径校验。
- 放宽 `docs/ARCHITECTURE.md` 全局约束：移除全局「零外部贴图/纯程序化」与「统一 5 色阶火球色板」限制，使仓库支持特效、人物、动作、背景等通用像素风资产（含贴图与精灵表）。
- 精简根目录 `AGENTS.md`（移除旧根 `ARCHITECTURE.md` 与 `TASKS.md`），补全 `.gitignore` 系统与临时文件忽略规则。

## 2026-12-26

### Added
- (`3da0e96`) 新增全局泛型对象池 `VFXPool`（`common/vfx_pool.gd`）、一次性粒子模板 `HitSparkVFX`（`common/hit_spark_vfx.gd`）与自动化校验脚本 `tools/verify.ps1`。
- (`0b3a825`) 建立 Godot 4.8 防斜像素渲染层 `PixelVFXLayer` / `PixelVFXWrapper` 及首个独立特效「豪火球之术」（64 向世界射线极坐标遮挡爆裂、物理反弹打铁火星 `ForgingSpark` 与独立预览舞台 `demo_stage`）。

### Changed
- (`3da0e96`) 合并原 `autoload/` 与 `vfx/` 至公共目录 `common/`；豪火球与打铁火星全面接入 `VFXPool` 对象池并完成防拉丝与切图清理去重审计。
