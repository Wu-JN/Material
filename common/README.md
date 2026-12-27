# common — 公共像素特效框架与对象池

本目录统一存放所有特效共用的底层基础设施：防斜像素（Mixels）`SubViewport` 渲染容器、全局泛型对象池 `VFXPool` 以及一次性粒子池化模板 `HitSparkVFX`。

## 文件清单

| 文件 | 全局名 / 类名 | 用途 |
| :--- | :--- | :--- |
| `vfx_pool.gd` | Autoload `VFXPool` | **全局泛型对象池**：按 `PackedScene` 分桶管理，支持配对逻辑/视觉节点生成、切图防野指针与幂等回收 |
| `pixel_vfx_layer.tscn` / `.gd` | `PixelVFXLayer` | **全局相机同步特效层**：用于跨屏飞行、带世界坐标长拖尾的特效，兼容 `Stretch Aspect = expand` |
| `pixel_vfx_wrapper.tscn` / `.gd` | `PixelVFXWrapper` | **局部 `SubViewport` 容器**：用于范围固定、需要参与主世界 Y-Sort / Z-Index 遮挡排序的原地特效 |
| `hit_spark_vfx.gd` | `HitSparkVFX` | **一次性像素粒子模板**：继承 `GPUParticles2D`，开箱接入 `VFXPool`（浮点倒计时，无 `await`） |
| `screen_vfx_layer.tscn` / `.gd` | `ScreenVFXLayer` | **主视口顶层后处理层**：全屏二值化黑白冲击帧、全屏白闪与像素对齐径向空气折射波（`layer = 50`） |
| `impact_frame.gdshader` / `shockwave.gdshader` | Shader | 供 `ScreenVFXLayer` 使用的屏幕空间冲击帧与折射波 Shader（`hint_screen_texture` + `filter_nearest`） |
| `vfx_stage_director.gd` | `VFXStageDirector` | **通用舞台导演器**：duck-type 绑定特效请求信号（含 `hit_cue_requested`），管理压暗/缩放/整数像素震屏（支持 `deterministic_shake_seed`）与真实时钟防卡死顿帧 |
| `pixel_vfx.gdshaderinc` | Shader Include | **公共像素 Shader 库**：显式 `anim_time` 抽帧、`pvfx_imod`、噪声/`smin`、4×4 Bayer 硬裁、32 阶柔透、色板采样与吸附（禁读裸 `TIME`） |
| `pixel_dither.gdshader` | Shader | **Color / Soft 层标准材质**：`translucent=false` 走 1-bit Bayer 硬裁，`translucent=true` 走 32 阶柔透烟雾，支持色板吸附与 `hdr_scale` |
| `pixel_light.gdshader` | Shader | **Light 层标准材质**：`blend_add` 叠加发光，支持 `light_strength`、`quantize_steps` 像素阶梯化与 `hdr_scale` |
| `vfx_palettes.gd` | `VFXPalettes` | **标准色板库**：22 组暗→亮预设、`fit()` 重采样、`Constant` 硬切 `Gradient`、LDR/HDR(`RGBAF`) 1D 色表与 `to_vfx_palette()` 桥接工厂 |
| `vfx_palette.gd` | `VfxPalette` | **数据驱动调色板资源**：打包 `color_ramp` / `light_color` / `light_energy` / `glow_intensity` / `particle_gradient` 与可选元素手感覆盖（`particle_gravity_y` / `noise_turbulence`） |
| `palettes/palette_fire.tres` / `palette_water.tres` | `VfxPalette` 预设 | 标准示例资源：火焰（赤红高发光、负重力上飘）与水流（冰蓝低泛光、正重力下落） |
| `vfx_hit_cue.gd` | `VFXHitCue` | **打击锚点资源**：`time` / `freeze_duration` / `shake_*` / `push` / `skin` / `tag`（预留音效相位标识） |
| `vfx_timing.gd` | `VFXTiming` | **Act Timing 时序契约**：`windup` / `duration` / `recovery` / `loop` / `fps` / `hits: Array[VFXHitCue]` 唯一时间真源 |
| `vfx_space.gd` | `VfxSpace` | **全局 2.5D 空间标准**：锁定 `GROUND_Y_SCALE=0.5`、`HORIZON_Y=162`（地面占 40%）、`ARENA_BOUNDS` 与 4 层深度常数及椭圆/钳制辅助函数 |
| `vfx_seed.gd` | `VFXSeed` | **确定性种子派生工具**：解析 `seed`+`take`、派生子 RNG、递归锁定 `GPUParticles2D.use_fixed_seed=true`（兼容 `twin_of` 光晕孪生） |
| `arena/` | 公用试炼场 | **全项目唯一预览测试场景** `vfx_arena.tscn`（固定 40% 地面纵深、2.5D 透视网格、0.5 椭圆标尺、`y_sort` 木桩阵列、键鼠双模 HUD；**正式导出剔除**） |
| `stage_actor/` | 预览调试角色 | **3D 投影骑士施法者与弹簧稻草靶标**（`stage_knight_caster.tscn` / `stage_target_dummy.tscn`），供 `vfx_arena.tscn` 复用；**正式导出时随 `common/arena/` 一并剔除** |

---

## 1. VFXPool（全局泛型对象池）

在 `project.godot` 的 `[autoload]` 中注册为：
```ini
[autoload]
VFXPool="*res://common/vfx_pool.gd"
```
> 注意：`vfx_pool.gd` 作为 Autoload 单例占用全局标识符 `VFXPool`，脚本内部**不要**声明 `class_name VFXPool`。

### 核心机制
- **按 `PackedScene` 分桶**：内部维护 `var _pools: Dictionary = {}`，新增技能无需修改对象池代码。
- **常驻场景树复用**：休眠/激活只切换 `visible` 与 `process_mode`（`PROCESS_MODE_DISABLED` / `PROCESS_MODE_INHERIT`），避免高频 `add_child` / `remove_child`。
- **容器注册与切图防野指针**：
  - `register_vfx_root(vfx_root: Node)`（`PixelVFXLayer._ready()` 会按配置自动调用）
  - `register_world_root(world_root: Node)`（通常在关卡根节点 `_ready()` 中调用）
  - 监听已注册容器的 `tree_exiting` 信号，切图销毁容器时自动清空引用并清理属于该容器的池内节点，防止 `Previously freed` 报错。
- **鸭子类型入池协议**（不强求统一基类）：
  - `signal pool_finished(node: Node)`：实例化时自动连接到 `recycle`；
  - `func activate_from_pool(data: Dictionary) -> void`：出池激活（未实现时提供 `visible` / `process_mode` / 位置旋转兜底）；
  - `func deactivate_to_pool() -> void`：入池休眠；
  - `func apply_palette(palette: VfxPalette) -> void`（可选）：数据驱动换肤入口，传入 `null` 必须安全回退至默认配色与参数，防止池复用串色。
- **幂等回收保护**：`recycle(node)` 使用元数据 `_in_pool` 防止同帧重复入池。

### 常用接口
```gdscript
# 预热对象池（is_visual = true 放入 vfx_root，false 放入 world_root）
VFXPool.prewarm(FIREBALL_SCENE, 4, false)
VFXPool.prewarm(FIREBALL_VISUAL_SCENE, 4, true)

# 生成纯视觉特效（如一次性受击火花）
var spark := VFXPool.spawn_visual(HIT_SPARK_SCENE, world_pos, rot)

# 生成逻辑 + 视觉分离的配对特效（视觉节点先休眠传入 data["visual"]，由逻辑侧归位后统一唤醒防拉丝）
var fb := VFXPool.spawn_paired(FIREBALL_SCENE, FIREBALL_VISUAL_SCENE, pos, dir, {
	"caster": self,
	"vfx_layer": vfx_layer,
})

# 手动归还持续型特效
VFXPool.recycle(node)

# 调试用：查询当前处于池中休眠状态的可用实例数
var available := VFXPool.get_pool_count(FIREBALL_SCENE)
```

---

## 2. PixelVFXLayer（全局相机同步层）

### 节点结构
```text
PixelVFXLayer (CanvasLayer, layer = 1)
├── DisplayRect (TextureRect)      # Top-Left 锚点，脚本按 1:1 居中放置，Ignore Size / Scale, Nearest
└── SubViewport (SubViewport)      # transparent_bg, MSAA 2D = Disabled, Nearest, Pixel Snap
    ├── VFXCamera (Camera2D)       # .round() 实时同步主相机位置、缩放与旋转
    └── VFXRoot (Node2D)           # 所有动态生成的纯视觉特效挂载点
```

### 关键配置与特性
- **Inspector**：
  - `main_camera`：拖入主世界正在使用的 `Camera2D`（`process_priority = 100`，确保在相机跟随/震屏后再同步）。
  - `base_resolution`：仅作无视口时的兜底默认值，默认 `Vector2i(480, 270)`；运行时自动跟随主视口实时可见尺寸。
  - `camera_zoom_divisor`：若主窗口逻辑分辨率就是 `480x270`（`canvas_items`），保持 `1.0`；若窗口是 `1920x1080` 且靠主相机 `zoom = (4, 4)` 放大像素画，此处填 `4.0`。
  - `register_as_default_pool_root`：默认为 `true`，在 `_ready()` 中自动执行 `VFXPool.register_vfx_root(vfx_root)`。若场景同时放置了双层 `PixelVFXLayer`（如 `Layer = -1` 底层与 `Layer = 1` 顶层），请将副层设为 `false`，避免抢占默认视觉池容器。
- **宽屏 `Stretch Aspect = expand` 自适应**：自动监听主视口 `size_changed` 信号，向上取整并补齐偶数更新 `SubViewport.size`，同时将 `DisplayRect` 按 `1:1` 居中放置（避免拉伸变形与 `Camera2D` 半像素抖动）。搭配 `Stretch Scale Mode = integer` 效果最佳。
- **组名**：节点在 `_ready()` 中自动加入组 `&"pixel_vfx_layer"`，供特效脚本自动查找。
- **非池化兼容接口**：
  ```gdscript
  var visual := vfx_layer.spawn_vfx(visual_scene, world_pos, rotation)
  ```

---

## 3. PixelVFXWrapper（局部 Y-Sort 容器）

### 节点结构
```text
PixelVFXWrapper (Node2D)           # 直接放进主世界参与 Y-Sort / Z-Index
├── DisplaySprite (Sprite2D)       # Nearest，动态绑定 SubViewport 纹理
└── SubViewport (SubViewport)      # 默认 128x128, transparent_bg, MSAA 2D = Disabled, Nearest
    └── VFXContainer (Node2D)      # 固定在画布中心 (canvas_size * 0.5)
```

### 调用方式
```gdscript
var wrapper := wrapper_scene.instantiate() as PixelVFXWrapper
wrapper.canvas_size = Vector2i(128, 128)
add_child(wrapper)
wrapper.spawn_local_vfx(my_local_vfx_scene)
```

---

## 4. HitSparkVFX（一次性粒子特效池化模板）

适用于受击火花、爆炸碎屑、尘土等纯视觉 `One-Shot` 粒子特效。

### 使用方式
1. 新建场景，根节点为 `GPUParticles2D`，挂载 `res://common/hit_spark_vfx.gd` 并配置好 `process_material`、`texture`（`Nearest`）、`lifetime` 与 `one_shot = true`。
2. 调整导出的 `extra_tail_margin`（默认 `0.05` 秒，给粒子尾帧留出回收缓冲）。
3. 通过对象池调用：
   ```gdscript
   VFXPool.spawn_visual(MY_HIT_SPARK_SCENE, hit_pos, hit_normal.angle())
   ```
   内部自动执行“归位缩放 → 恢复可见/处理 → `restart()` 发射 → `_process(delta)` 浮点倒计时 → `pool_finished.emit(self)` 回收”。

---

## 5. ScreenVFXLayer（主视口顶层后处理层）

挂载于主视口（如特效逻辑节点或关卡根节点下，**切勿**放进 `PixelVFXLayer` 的 `SubViewport`），使 `hint_screen_texture` 可完整采样主世界 + 特效层合成画面。

### 常用接口
```gdscript
screen_fx.set_impact_frame(true, world_pos, false, 0.36, 0.42) # 开关二值化黑白冲击帧
screen_fx.trigger_white_flash(0.95, 0.20)                      # 全屏白闪
screen_fx.trigger_shockwave(world_pos, 0.55, 1.35, 0.045)      # 屏幕空间径向空气折射波
screen_fx.reset_immediate()                                    # 强制清零隐藏（兜底防卡死）
```

---

## 6. VFXStageDirector（通用舞台演出导演器）

非 Autoload 轻量节点，默认 `process_priority = 0`（早于 `PixelVFXLayer` 的 `100` 更新相机），按鸭子类型自动绑定并判重以下信号：
- `atmosphere_darken_requested(target_color: Color, duration: float)`
- `camera_zoom_requested(zoom_scale: float, duration: float)`
- `camera_shake_requested(intensity: float, duration: float)`
- `hitstop_requested(duration: float, time_scale: float)`（基于 `Time.get_ticks_usec()` 真实时钟，绝不卡死）
- `reset_environment_requested()`

调用方式：将 `vfx_stage_director.gd` 挂到关卡节点下，连好 `camera` 与 `canvas_modulate`，每次出池特效后调用 `stage_director.bind_vfx_signals(effect_node)` 即可。

---

## 7. 标准出池参数、三层材质与开发必查提醒

### 标准 `VFXPool` 出池 `params` 约定键
- `seed: int` / `take: int`：确定性种子与变体偏移（`VFXSeed.resolve_seed`）。
- `palette: VfxPalette`（推荐，兼容 `PackedColorArray` 与 `palette_preset: String`）：数据驱动换肤，通过 `apply_palette(palette)` 注入；**严禁在具体技能 Shader 中写死 RGB 色值**。
- `light_scale: float`：Light 层与光源强度倍率（默认 `1.0`）。
- `flip: bool`：水平镜像；`speed_scale: float`：播放倍速（`0.0` 可供宿主独立顿帧）。
- `target_parent: Node`：覆盖默认 `_vfx_root`（支持双层 `PixelVFXLayer` 前后景同场景分桶池化）。

### Color / Soft / Light 三层像素材质规范
- **Color 层**（主体硬边像素）：`pixel_dither.gdshader`（`translucent = false`），4×4 Bayer 1-bit 硬裁 + 可选色板吸附。
- **Soft 层**（烟雾/水汽/尘土）：`pixel_dither.gdshader`（`translucent = true`），32 阶 Bayer 柔透，杜绝棋盘格假烟与色带。
- **Light 层**（光晕/辉光）：`pixel_light.gdshader`（`blend_add`），叠在 Color 之上；粒子光晕设元数据 `twin_of` 与主粒子共享种子。

### 离线 `BAKED` 预留位契约（高频小特效）
- 未来受击火花/尘土/星芒可用 `Node2D` 包裹 `ColorSprite: AnimatedSprite2D` + 可选 `LightSprite: AnimatedSprite2D`（`pixel_light.gdshader`），加载 `.res` `SpriteFrames`，显式 `centered = false`、`offset = -pivot`、`TEXTURE_FILTER_NEAREST`，实现鸭子类型入池协议即可零改动接入 `VFXPool.spawn_visual()`。

### 公共预览资源 `common/arena/` & `common/stage_actor/`（仅调试用，导出请剔除）
- `common/arena/vfx_arena.tscn`：全项目唯一 2.5D 测试道场，禁止为单个技能另建独立测试舞台。
- `stage_knight_caster.tscn`（`StageKnightCaster`）：3D 投影骑士，11 种武器，内置 `cast_fire` / `cast_staff` / `sword_slash` / `heavy_slam` 预设，`get_cast_origin_world()` 获取施法点。
- `stage_target_dummy.tscn`（`StageTargetDummy`）：Layer 3（`Enemy`）弹簧稻草靶标，支持 `apply_hit_cue()`、7 种元素染色与稻草迸溅。

---

## 三个关键避坑点

1. **光照无法跨 `SubViewport` 传递**：放在 `SubViewport` 里的 `PointLight2D` 照不到主世界的角色和地面。请将 `PointLight2D` 留在主世界逻辑节点上。
2. **物理世界隔离**：`SubViewport` 默认拥有独立的 `World2D`，里面的 `Area2D` / `CharacterBody2D` 检测不到主世界碰撞体。推荐采用**逻辑与表现分离**——碰撞体留在主世界，仅把纯视觉节点放入 `PixelVFXLayer` 并用 `RemoteTransform2D` 或脚本同步坐标。
3. **必须关闭 `MSAA 2D`**：`SubViewport` 的 `msaa_2d` 必须为 `Disabled`（两个容器脚本均已在 `_ready()` 中强制锁定），否则边缘会产生半透明灰边。
