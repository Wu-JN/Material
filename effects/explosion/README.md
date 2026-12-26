# explosion — 爆裂魔法（Explosion）垂直切片

伪 2.5D 像素风「爆裂魔法」完整演出版特效（总时长约 `5.5s`），采用逻辑/视觉/全屏后处理三层分离架构，常驻 `VFXPool` 单实例复用。

## 文件清单

| 文件 | 角色 | 说明 |
| :--- | :--- | :--- |
| `explosion.tscn` / `explosion_logic.gd` | 主世界逻辑层 | 4 阶段确定性浮点状态机、引爆帧瞬时 `intersect_shape` 范围判定、`PointLight2D`、托管顶层 `ScreenVFXLayer` |
| `explosion_visual.tscn` / `explosion_visual.gd` | 离屏纯视觉层 | 挂载于 `PixelVFXLayer.VFXRoot`：3 层地面 2.5D + 2 层高空悬浮魔法阵、地面冲击波气浪、通天火柱、翻滚穹顶、弹坑余温与 4 组像素粒子 |
| `magic_circle.gdshader` | Shader | 极坐标程序化魔法阵（含 `use_custom_mask` 黑白贴图扩展位）、气浪环模式、纯白奇点模式 |
| `explosion_pillar.gdshader` | Shader | 16 FPS 抽帧 + 5 阶量化噪声 + 5 色阶硬切（纯白→亮金→橘红→深赤→黑烟）+ 向上溶解 |
| `crater_decal.gdshader` | Shader | 2.5D 焦黑弹坑与赤红裂纹余温冷却，Bayer 4x4 有序抖动 `discard` 淡出 |
| `demo_stage.tscn` / `demo_stage.gd` | 独立测试舞台 | 含参照物、施法者剪影、Layer 3 靶标、`VFXStageDirector` 与 `HDR Glow`；`Space`/左键释放、`R` 打断 |

> **复用至 `common/` 的基础设施**：本切片复用了 `res://common/screen_vfx_layer.tscn`（`impact_frame.gdshader` + `shockwave.gdshader`）与 `res://common/vfx_stage_director.gd`（环境压暗 / 镜头缩放 / 整数像素震屏 / 真实时钟防卡死顿帧）。

## 四阶段时间轴

1. **0.00s ~ 1.80s（CHANTING）**：地面 3 层 + 高空 2 层魔法阵错峰展开并正反旋转，升腾火星，压暗至深紫红，相机拉远至 `0.78x`。
2. **1.80s ~ 2.40s（COLLAPSE）**：
   - `1.80s ~ 2.20s`：加速旋转坍缩，切换向心抽吸粒子，点亮纯白奇点。
   - `2.20s ~ 2.35s`（`0.15s`）：死寂停顿，仅剩奇点高频微颤。
   - `2.35s ~ 2.40s`（`0.05s`，约 3 帧）：顶层二值化黑白冲击帧交替极性反转。
3. **2.40s ~ 3.80s（DETONATION）**：引爆首帧关闭冲击帧 → 全屏白闪 + 径向空气折射波 + 地面椭圆气浪 + 通天火柱与翻滚穹顶 + 碎屑火花；同时触发 Layer 3 范围查询、重顿帧与强衰减震屏。
4. **3.80s ~ 5.50s（DISSOLVE）**：火柱与穹顶向上噪声溶解为暗红黑烟，地面焦黑弹坑冷却淡出，漫天飘落灰烬余烬，环境光与相机平滑恢复，播完自动归还 `VFXPool`。

## 对外信号协议（`ExplosionLogic`）

- `pool_finished(node: Node)`
- `phase_changed(phase: int)`
- `atmosphere_darken_requested(target_color: Color, duration: float)`
- `camera_zoom_requested(zoom_scale: float, duration: float)`
- `camera_shake_requested(intensity: float, duration: float)`
- `hitstop_requested(duration: float, time_scale: float)`
- `detonation_hit(center: Vector2, radius: float, hit_targets: Array[Node])`
- `reset_environment_requested()`

## 接入与自定义贴图

```gdscript
VFXPool.prewarm(EXPLOSION_LOGIC_SCENE, 1, false)
VFXPool.prewarm(EXPLOSION_VISUAL_SCENE, 1, true)
var exp := VFXPool.spawn_paired(EXPLOSION_LOGIC_SCENE, EXPLOSION_VISUAL_SCENE, target_pos, Vector2.RIGHT)
stage_director.bind_vfx_signals(exp)
```

替换自定义黑白魔法阵贴图时，选中任意魔法阵 `ColorRect` 的 `ShaderMaterial`，开启 `use_custom_mask = true` 并拖入 `Nearest` 黑白贴图至 `custom_mask_tex`，即可保留原有全部 HDR 脉冲、坍缩与消散效果。

## 跨项目移植清单

1. 复制 `common/` 与 `effects/explosion/`（可省略 `demo_stage.*` 与本 `README.md`）。
2. 注册 Autoload：`VFXPool = res://common/vfx_pool.gd`。
3. 关卡中放置 `PixelVFXLayer`、`CanvasModulate`、`Camera2D` 与 `VFXStageDirector`，若需 HDR 辉光可配合 `WorldEnvironment`（`BG_CANVAS` + `Glow`）并为 `PixelVFXLayer.sub_viewport` 开启 `use_hdr_2d = true`。
4. 对齐受击层掩码：`DamageArea.collision_mask = 4`（Layer 3 `Enemy`）。
