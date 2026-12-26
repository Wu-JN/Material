# ARCHITECTURE.md — 长期静态架构记忆

> 本文件保存**低频变化**的项目全局架构、模块契约、状态流转、关键设计决策与开发铁律。新开会话的 AI Agent 只需先读本文件 + `TASKS.md`，即可在不盲扫仓库的前提下准确开工。

---

## 1. 项目定位与硬性约束

- **引擎**：Godot `4.8.stable`（Forward+ 渲染器），GDScript 2.0 静态类型。
- **目标**：可跨项目复用的 2D 像素风程序化特效素材库，每个独立特效位于同级 `snake_case` 子目录，公共基础设施统一归档在 `common/`。
- **分辨率与拉伸**：基准逻辑分辨率 `480x270`，`window/stretch/mode = "canvas_items"`，兼容 `Stretch Aspect = expand` 宽屏适配。
- **像素美术硬约束**：
  - 零外部美术贴图依赖（纯程序化 Noise / Shader / `_draw()` / `GPUParticles2D`）。
  - 所有节点与 Shader 采样器必须显式锁定 `Nearest`（禁止仅依赖工程默认过滤）。
  - `Gradient` 必须设为 `Interpolation Mode = Constant` 硬色阶切换；Shader 使用 `discard` 硬裁剪；严禁高斯模糊或柔和渐变。
  - 所有离屏 `SubViewport` 强制 `msaa_2d = Viewport.MSAA_DISABLED`。
- **统一 5 色阶色板**（由内到外硬切换）：
  `#FFF7D6`（核心白黄） → `#FFCC33`（亮黄） → `#FF661A`（炽橙） → `#B31B1B`（暗红） → `#2B1B1E`（黑烟）。
- **物理层约定**（`project.godot`）：
  - `Layer 1 = World`（地形/墙体；同时用于 64 向爆炸遮挡射线与 `ForgingSpark` 反弹）
  - `Layer 2 = Projectile`（火球投射物）
  - `Layer 3 = Enemy`（敌人）

---

## 2. 目录结构与完整文件 / UID 索引

```text
Material/
├── AGENTS.md                 # 自动加载的 Agent 启动/交接协议（极简入口）
├── ARCHITECTURE.md           # 本文件：长期静态架构与设计决策
├── TASKS.md                  # 短期动态记忆：阶段进度、已完成、待办、踩坑、续传步骤
├── project.godot             # 本地开发/预览工程配置（移植素材时无需复制）
├── common/                   # 公共基础设施（对象池 + 防斜像素容器 + 模板）
│   ├── vfx_pool.gd(.uid)
│   ├── pixel_vfx_layer.tscn / .gd(.uid)
│   ├── pixel_vfx_wrapper.tscn / .gd(.uid)
│   ├── hit_spark_vfx.gd(.uid)
│   └── README.md             # 模块级移植/使用说明（按需阅读）
├── great_fireball/           # 豪火球之术独立特效模块
│   ├── great_fireball.tscn / .gd(.uid)
│   ├── great_fireball_visual.tscn / .gd(.uid)
│   ├── great_fireball.gdshader(.uid)
│   ├── forging_spark.tscn / .gd(.uid)
│   ├── forging_spark_visual.tscn / .gd(.uid)
│   ├── demo_stage.tscn / .gd(.uid)
│   └── README.md             # 模块级调参/使用说明（按需阅读）
└── tools/                    # Agent 自动化校验工具（含 .gdignore，Godot 不导入）
    ├── .gdignore
    └── verify.ps1
```

| 文件路径 | 全局名 / 类名 | UID | 核心职责 |
| :--- | :--- | :--- | :--- |
| `common/vfx_pool.gd` | Autoload `VFXPool` | `uid://da5pgdd8uh8kh` | 全局泛型对象池单例（**禁止**在脚本内声明 `class_name VFXPool`） |
| `common/pixel_vfx_layer.tscn` | — | `uid://buagcu3kge1ki` | 全局相机同步离屏渲染层场景 |
| `common/pixel_vfx_layer.gd` | `PixelVFXLayer` | `uid://bn30o0e3hcg3h` | 同步主相机、自适应 `expand` 宽屏偶数分辨率、自动注册默认 `vfx_root` |
| `common/pixel_vfx_wrapper.tscn` | — | `uid://iol7teon44h1` | 局部 `128x128` Y-Sort / Z-Index 离屏容器场景 |
| `common/pixel_vfx_wrapper.gd` | `PixelVFXWrapper` | `uid://bnegcwoq0hip5` | 局部 `SubViewport` 像素锁定与中心挂载封装 |
| `common/hit_spark_vfx.gd` | `HitSparkVFX` | `uid://763ek3p21f12` | 一次性 `GPUParticles2D` 对象池模板（浮点倒计时，无 `await`） |
| `great_fireball/great_fireball.tscn` | — | `uid://ccbg571agqv2k` | 火球主世界逻辑场景（`Area2D` + `PointLight2D` + `RemoteTransform2D`） |
| `great_fireball/great_fireball.gd` | `GreatFireball` | `uid://df43rbk8rid7t` | 状态机、移动碰撞、表面法线探测、64 向遮挡采样、火星延迟生成、对象池协议 |
| `great_fireball/great_fireball_visual.tscn` | — | `uid://6mpm8gkfsk6s` | 火球离屏纯视觉场景（`176x128` `ColorRect` + 5 个 `GPUParticles2D`） |
| `great_fireball/great_fireball_visual.gd` | `GreatFireballVisual` | `uid://bj7abmidqrbvd` | 驱动 Shader uniform 与半球爆炸粒子、严格防拉丝 4 步出池激活 |
| `great_fireball/great_fireball.gdshader` | Shader | `uid://qh6rfc5nxy3r` | 零贴图程序化火焰、16 FPS 抽帧、双层爆裂与 64 向极坐标遮挡裁剪 |
| `great_fireball/forging_spark.tscn` | — | `uid://c5bchd5mk6lne` | 独立物理火星场景（`CharacterBody2D` + 微型 `PointLight2D`） |
| `great_fireball/forging_spark.gd` | `ForgingSpark` | `uid://coao77pspq3pr` | 重力/阻力/弹性反弹物理模拟、反弹微亮脉冲、对象池协议 |
| `great_fireball/forging_spark_visual.tscn` | — | `uid://yrgkwm37akts` | 火星离屏纯视觉场景 |
| `great_fireball/forging_spark_visual.gd` | `ForgingSparkVisual` | `uid://bms72pfqcfrm4` | `_draw()` 绘制 `0.24s` 无抗锯齿线性长拖尾、V 字折线与 `5x5` 反弹十字星芒 |
| `great_fireball/demo_stage.tscn` | — | `uid://c3o2cwx1sqqgf` | 独立预览舞台（暗色场景、施法者剪影、可开关石墙、震屏） |
| `great_fireball/demo_stage.gd` | — | `uid://db72hjuhiv20p` | 对象池预热、`Space`/左键发射、`W` 开关石墙、整数像素震屏 |

> **按需深入**：修改或调参某个模块前，再单独读取 `common/README.md` 或 `great_fireball/README.md` 及目标脚本，避免预加载无关文件。

---

## 3. 核心模块职责与对外契约

### 3.1 `VFXPool`（`common/vfx_pool.gd`，Autoload）
- **分桶管理**：`var _pools: Dictionary = {}`（键为 `PackedScene`，值为休眠 `Array[Node]`）；新增特效无需改池代码。
- **容器注册与切图清理**：
  - `register_vfx_root(vfx_root: Node)` / `register_world_root(world_root: Node)`
  - 自动监听 `tree_exiting`（`CONNECT_ONE_SHOT`），切图销毁容器时清空引用并剔除该子树下的全部池内节点。
- **公共 API**：
  - `prewarm(scene: PackedScene, count: int, is_visual: bool = true) -> void`
  - `spawn_visual(scene: PackedScene, pos: Vector2, rot: float = 0.0, params: Dictionary = {}) -> Node`
  - `spawn_paired(logic_scene: PackedScene, visual_scene: PackedScene, pos: Vector2, dir: Vector2, params: Dictionary = {}) -> Node`（视觉节点先休眠通过 `data["visual"]` 传给逻辑节点）
  - `recycle(node: Node) -> void`（元数据 `_in_pool` 保证同帧幂等）
  - `get_pool_count(scene: PackedScene) -> int`
- **鸭子类型入池协议**（不强制继承基类）：
  - `signal pool_finished(node: Node)`：实例化时自动连接至 `recycle`
  - `func activate_from_pool(data: Dictionary) -> void`：出池激活（未实现时提供位置/旋转/`visible`/`process_mode` 兜底）
  - `func deactivate_to_pool() -> void`：入池休眠

### 3.2 `PixelVFXLayer`（`common/pixel_vfx_layer.gd`）
- 节点：`CanvasLayer`（`process_priority = 100`）→ `DisplayRect (TextureRect)` + `SubViewport` → `VFXCamera (Camera2D)` + `VFXRoot (Node2D)`。
- 导出项：`main_camera`、`base_resolution`（默认 `480x270`）、`camera_zoom_divisor`（默认 `1.0`）、`register_as_default_pool_root`（默认 `true`）。
- 行为：`_ready()` 加入组 `&"pixel_vfx_layer"`，监听主视口 `size_changed` 动态同步偶数尺寸 `SubViewport` 并 `1:1` 居中放置 `DisplayRect`；若 `register_as_default_pool_root == true`，自动调用 `VFXPool.register_vfx_root(vfx_root)`。
- 兼容非池化接口：`spawn_vfx(vfx_scene: PackedScene, world_pos: Vector2, rot: float = 0.0) -> Node2D`。

### 3.3 `PixelVFXWrapper`（`common/pixel_vfx_wrapper.gd`）
- 节点：`Node2D`（参与主世界 Y-Sort / Z-Index）→ `DisplaySprite (Sprite2D)` + `SubViewport`（默认 `128x128`）→ `VFXContainer (Node2D)`（居中）。
- 接口：`spawn_local_vfx(vfx_scene: PackedScene) -> Node2D`。

### 3.4 `HitSparkVFX`（`common/hit_spark_vfx.gd`）
- 继承 `GPUParticles2D`，导出 `extra_tail_margin: float = 0.05`。
- 完整实现 `pool_finished` / `activate_from_pool` / `deactivate_to_pool`，用 `_process(delta)` 浮点倒计时等待 `lifetime / speed_scale + extra_tail_margin` 后自动回池。

### 3.5 `great_fireball` 模块
- **逻辑侧（主世界）**：`GreatFireball`（`Area2D`，`collision_layer = 2, collision_mask = 5`）与 `ForgingSpark`（`CharacterBody2D`，`collision_layer = 0, collision_mask = 1`）。对外信号：`GreatFireball.exploded(hit_position, hit_target)`、`ForgingSpark.bounced(bounce_pos, normal)`。
- **视觉侧（`PixelVFXLayer.VFXRoot`）**：`GreatFireballVisual` 与 `ForgingSparkVisual`，无碰撞、无光源，仅负责渲染。
- **双路径统一**：`GreatFireball` 通过 `_begin_launch_sequence(spawn_pos, is_pooled_activation)` 和 `_bind_visual_sync()` 统一池化复用与独立 `F6` 预览；`ForgingSpark` 通过 `_ensure_visual()` 与 `_reset_spark_light()` 复用视觉与光源初始化。

---

## 4. 数据、控制与状态流转

### 4.1 配对生成与跨视口同步流
```text
Caller (demo_stage.gd)
  └── VFXPool.spawn_paired(FIREBALL_SCENE, FIREBALL_VISUAL_SCENE, pos, dir, params)
        ├── _acquire(visual_scene, vfx_root)   ──► 休眠态传入 data["visual"]
        ├── _acquire(logic_scene, world_root)  ──► GreatFireball.activate_from_pool(data)
        │     ├── _begin_launch_sequence()     ──► 归位 + 重置缩放/半径/状态
        │     ├── _bind_visual_sync()          ──► RemoteTransform2D 绑定视觉节点 + force_update_cache()
        │     ├── _visual.activate_from_pool() ──► 4 步防拉丝唤醒 Shader 与粒子
        │     └── set_deferred 启用碰撞 + call_deferred 开启 PointLight2D
        └── 调用方连接信号前必判: if not fb.exploded.is_connected(cb):
```

### 4.2 豪火球生命周期状态机
```text
[LAUNCHING] 0.0~0.20s（嘴部锁喷 + 头部膨胀，半径 6.0→16.0）
     │
     ▼
[FLYING]    0.20~0.29s 火流急速收束断离，之后纯椭圆流线飞行
     ├── 分支 A：未碰撞且 超时(max_lifetime=5.0s) 或 超距(maxf(960, viewport_w + 160))
     │     ▼
     │   [DESPAWNING] 隐藏主体、停发尾迹（不爆炸），等待粒子消散
     │     ▼
     │   pool_finished.emit(self) ──► VFXPool.recycle（同时回收关联 visual）
     │
     └── 分支 B：body_entered / area_entered 命中物体
           ▼
         [EXPLODING]
           ├── set_deferred 关闭 monitoring / monitorable
           ├── _probe_impact_surface()：退回碰撞表面外侧 2.5px，置 rotation = 0.0
           ├── _sample_explosion_occlusion()：64 条 Layer 1 世界射线 → occlusion_dists[64]
           ├── _visual.trigger_explosion(impact_normal, occlusion_dists)（半球粒子 + Shader 遮挡）
           ├── call_deferred(&"_spawn_forging_sparks") → 4~6 颗 ForgingSpark（±72° 扇形）
           ├── 阶梯式 PointLight2D 爆闪与衰减，exploded.emit()
           ▼
         等待 maxf(explode_duration, 爆炸粒子最长 lifetime) + 0.12s
           ▼
         pool_finished.emit(self) ──► VFXPool.recycle（同时回收关联 visual）
```

### 4.3 切图清理流
```text
vfx_root 或 world_root 触发 tree_exiting
  └── VFXPool._on_registered_root_exiting(exiting_root, is_vfx)
        ├── 清空对应根引用与回调
        └── _purge_for_root(exiting_root) ──► 剔除失效及 belonging to exiting_root 的池内节点，空桶直接 erase
```

---

## 5. 技术选型与关键设计决策（为什么这么写）

| # | 决策 | 原因（Why） | 禁止违背的红线 |
| :--- | :--- | :--- | :--- |
| 1 | 全局相机同步 `SubViewport`（`PixelVFXLayer`）作为主方案 | 消除 `canvas_items` 模式下旋转/缩放粒子的斜像素（Mixels），同时不裁切 `local_coords = false` 跨屏长拖尾 | 跨屏飞行/长拖尾特效不要塞进小尺寸局部画布 |
| 2 | 逻辑与表现分离（碰撞/光照留主世界，火焰/粒子进 `SubViewport`） | `PointLight2D` 无法跨 `SubViewport` 照亮主世界；`SubViewport` 默认拥有独立物理 `World2D` | 不要把 `Area2D`/`CharacterBody2D`/`PointLight2D` 放进 `PixelVFXLayer` |
| 3 | `DisplayRect` 用 `PRESET_TOP_LEFT` + 偶数 `ceil` + `1:1` 居中尺寸 | 兼容 `Stretch Aspect = expand` 宽屏无拉伸，并消除奇数画布尺寸导致的 `Camera2D` 半像素抖动 | 不要改回 `Full Rect` 强行拉伸或去掉 `w += w & 1` |
| 4 | `PixelVFXLayer.register_as_default_pool_root` 导出开关 | 支持双层 `PixelVFXLayer`（如 `Layer = -1` 底层与 `Layer = 1` 顶层）共存时不互相抢注默认视觉池根 | 双层布置时副层必须设为 `false` |
| 5 | 鸭子类型对象池 + 常驻场景树（仅切 `visible`/`process_mode`） | 零继承耦合、新增技能无需修改 `VFXPool`，避免高频 `add_child`/`remove_child` 分配与卡顿 | 不要强加公共基类或把入池改为 `remove_child` |
| 6 | 视觉出池严格 4 步顺序 | 先归位缩放旋转 → 重置动态 Shader uniform → 恢复 `visible`/`process_mode` → `restart()` 粒子；否则世界坐标粒子会从上次爆炸点拉丝到新发射点 | 严禁在归位前 `restart()` 或 `emitting = true` |
| 7 | 爆炸时归零 `rotation = 0.0` + 64 向 Layer 1 射线传 `occlusion_dists[64]` | 使 Shader 内 `atan(pos.y, pos.x)` 与世界射线角度严格 `1:1` 对齐，实现真实墙面/地面不穿墙裁剪 | 不要在未归零旋转下采样极坐标遮挡或修改 Shader 角度基准 |
| 8 | `call_deferred` 生成火星 + `_process(delta)` 浮点倒计时替代 `await` | 物理回调内直接增删物理体会触发 `flushing queries` 报错；`await create_timer` 在池化复用时会协程悬空 | 物理回调内严禁同步创建物理体；池化视觉节点严禁使用 `await create_timer` |

---

## 6. AI 开发铁律、移植清单与验证命令

### 6.1 路径、UID 与编码铁律
- **新增特效**：在仓库根目录新建同级 `snake_case` 子目录（如 `chidori/`）；演示场景统一命名为 `demo_stage.tscn` / `demo_stage.gd`。
- **路径规则**：同一特效目录内的 `.gd` 必须使用相对路径 `preload("./...")`；跨目录仅引用 `res://common/...`；严禁硬编码自身绝对路径 `res://<effect>/...`。
- **UID 保护**：所有 `.uid` 文件必须与源码/场景成对保留；移动/改名时只改 `.tscn` 内的 `path="..."`，**保留原有 `uid="uid://..."`**；严禁在 headless 模式下用 `ResourceSaver.save()` 重写 `.tscn`。
- **资源隔离与输入**：多实例共用的 `ShaderMaterial` 与 `CircleShape2D` 必须在 `_ready()` 中 `.duplicate()` 或设 `Local to Scene`；特效核心脚本禁止绑定自定义 Input Map。
- **池化防护**：支持 `F6` 独立预览的 `auto_launch` 在 `_ready()` 必须判断 `not get_meta(&"_pool_managed", false)`；复用节点信号连接前必判 `is_connected`；`vfx_pool.gd` 内严禁声明 `class_name VFXPool`。

### 6.2 跨项目移植清单
1. **不要复制 `project.godot`**。
2. 复制目标特效目录（忽略 `demo_stage.*`、`README.md`）与公共目录 `common/` 到新项目 `res://common/`。
3. 在新项目 `Project Settings -> Globals -> Autoload` 注册 `res://common/vfx_pool.gd` 为 `VFXPool`。
4. 编辑器内刷新 / 重开工程重建 UID 索引。
5. 对齐新项目物理层：`GreatFireball`（`layer=2, mask=5`，遮挡射线查 `Layer 1`）、`ForgingSpark`（`layer=0, mask=1`）。
6. 若含 `PointLight2D`，确保主场景有适当暗度的 `CanvasModulate` 或暗背景。

### 6.3 统一验证命令（Windows PowerShell 5.1）
```powershell
# 静态路径检查 + Godot --import + 全仓 .tscn Headless 加载测试
powershell -ExecutionPolicy Bypass -File tools\verify.ps1

# 追加 Vulkan Forward+ 实机渲染冒烟测试（涉及 Shader / 粒子 / 遮挡 / 对象池时必跑）
powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Vulkan
```
