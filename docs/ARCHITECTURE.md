# ARCHITECTURE.md — 长期静态架构记忆

> 本文件保存低频变化的全局架构、模块契约、核心流程与设计决策。新会话请先读本文件 + `docs/TASKS.md`，再按需读取目标模块，避免盲扫全仓。

## 1. 项目基线与硬性约束

- **引擎与入口**：Godot `4.8.stable`（Forward+），GDScript 2.0 静态类型；主场景 `res://effects/great_fireball/demo_stage.tscn`。
- **分辨率与拉伸**：基准逻辑分辨率 `480x270`，`window/stretch/mode = "canvas_items"`，兼容 `Stretch Aspect = expand` 宽屏适配。
- **物理层约定**（`project.godot`）：`Layer 1 = World`（地形/墙体、64 向遮挡射线与火星反弹）、`Layer 2 = Projectile`（火球投射物）、`Layer 3 = Enemy`（敌人）。
- **像素美术硬约束**：所有采样器与节点显式锁定 `Nearest`；`Gradient` 用 `Constant` 硬切换；Shader 用 `discard` 硬裁剪；离屏 `SubViewport` 强制 `msaa_2d = Viewport.MSAA_DISABLED`。

## 2. 目录架构与完整文件 / UID 索引

```text
Material/
├── .agents/                  # Agent 治理层（含空 .gdignore）
│   └── rules/                # gdscript.md (*.gd) + docs-sync.md (always_on)
├── docs/                     # 外置记忆层（含空 .gdignore）
│   ├── ARCHITECTURE.md       # 本文件：长期静态架构与 UID 索引
│   ├── TASKS.md              # 短期动态记忆：进度、待办、踩坑、模板
│   └── CHANGELOG.md          # 历史变更归档（按需查阅，启动不默认读取）
├── AGENTS.md                 # 根目录 Agent 总治理入口
├── project.godot             # 本地预览工程配置（移植时无需复制）
├── common/                   # 全局通用基础设施（对象池 + 防斜像素容器 + 模板）
├── effects/                  # 特效业务领域（垂直切片父目录）
│   └── great_fireball/       # 切片 1：豪火球之术（后续新特效同级新增）
└── tools/                    # 自动化校验脚本（含 .gdignore）
```

> **领域扩展约定**：所有新特效均放在 `effects/<snake_case>/`；后续若出现非特效领域（人物、动作、背景等），新增与 `effects/` 同级的根目录（如 `characters/`、`actions/`、`backgrounds/`），内部继续按功能垂直切片。各切片自包含其脚本、场景、Shader 或像素贴图/精灵表，保证整目录独立可移植。

| 文件路径 | 类名 / 全局名 | UID | 核心职责 |
| :--- | :--- | :--- | :--- |
| `common/vfx_pool.gd` | Autoload `VFXPool` | `uid://da5pgdd8uh8kh` | 全局泛型对象池单例（**禁**声明 `class_name VFXPool`） |
| `common/pixel_vfx_layer.tscn` | — | `uid://buagcu3kge1ki` | 全局相机同步离屏渲染层场景 |
| `common/pixel_vfx_layer.gd` | `PixelVFXLayer` | `uid://bn30o0e3hcg3h` | 同步主相机、宽屏偶数尺寸自适应、自动注册默认 `vfx_root` |
| `common/pixel_vfx_wrapper.tscn` | — | `uid://iol7teon44h1` | 局部 `128x128` Y-Sort / Z-Index 离屏容器场景 |
| `common/pixel_vfx_wrapper.gd` | `PixelVFXWrapper` | `uid://bnegcwoq0hip5` | 局部 `SubViewport` 像素锁定与中心挂载封装 |
| `common/hit_spark_vfx.gd` | `HitSparkVFX` | `uid://763ek3p21f12` | 一次性 `GPUParticles2D` 对象池模板（浮点倒计时，无 `await`） |
| `effects/great_fireball/great_fireball.tscn` | — | `uid://ccbg571agqv2k` | 火球主世界逻辑场景（`Area2D` + `PointLight2D` + `RemoteTransform2D`） |
| `effects/great_fireball/great_fireball.gd` | `GreatFireball` | `uid://df43rbk8rid7t` | 状态机、碰撞、表面法线探测、64 向遮挡采样、火星生成、入池协议 |
| `effects/great_fireball/great_fireball_visual.tscn` | — | `uid://6mpm8gkfsk6s` | 火球离屏纯视觉场景（`176x128` `ColorRect` + 5 组 `GPUParticles2D`） |
| `effects/great_fireball/great_fireball_visual.gd` | `GreatFireballVisual` | `uid://bj7abmidqrbvd` | 驱动 Shader uniform 与半球爆炸粒子、4 步防拉丝激活 |
| `effects/great_fireball/great_fireball.gdshader` | Shader | `uid://qh6rfc5nxy3r` | 零贴图火焰、16 FPS 抽帧、双层爆裂与 64 向极坐标遮挡裁剪 |
| `effects/great_fireball/forging_spark.tscn` | — | `uid://c5bchd5mk6lne` | 独立物理火星场景（`CharacterBody2D` + 微型 `PointLight2D`） |
| `effects/great_fireball/forging_spark.gd` | `ForgingSpark` | `uid://coao77pspq3pr` | 重力/阻力/弹性反弹物理、微亮脉冲、对象池协议 |
| `effects/great_fireball/forging_spark_visual.tscn` | — | `uid://yrgkwm37akts` | 火星离屏纯视觉场景 |
| `effects/great_fireball/forging_spark_visual.gd` | `ForgingSparkVisual` | `uid://bms72pfqcfrm4` | `_draw()` 绘制 `0.24s` 线性拖尾、V 字折线与 `5x5` 反弹星芒 |
| `effects/great_fireball/demo_stage.tscn` | — | `uid://c3o2cwx1sqqgf` | 独立预览舞台（暗色场景、施法者剪影、可开关石墙、震屏） |
| `effects/great_fireball/demo_stage.gd` | — | `uid://db72hjuhiv20p` | 对象池预热、`Space`/左键发射、`W` 开关石墙、整数像素震屏 |

## 3. 模块职责与对外契约

### 3.1 `common/` 公共基础设施
- **`VFXPool`（`common/vfx_pool.gd`，Autoload）**：
  - 按 `PackedScene` 分桶管理休眠节点；新增特效无需改池代码。
  - 容器注册：`register_vfx_root(vfx_root)` / `register_world_root(world_root)`，绑定 `tree_exiting`（`CONNECT_ONE_SHOT`）自动切图清理。
  - API：`prewarm(scene, count, is_visual)`、`spawn_visual(scene, pos, rot, params)`、`spawn_paired(logic_scene, visual_scene, pos, dir, params)`、`recycle(node)`（`_in_pool` 幂等保护）、`get_pool_count(scene)`。
  - 鸭子类型入池协议：`signal pool_finished(node)`、`activate_from_pool(data: Dictionary)`、`deactivate_to_pool()`。
- **`PixelVFXLayer`（`common/pixel_vfx_layer.gd`）**：`CanvasLayer (process_priority=100)`，自动入组 `&"pixel_vfx_layer"`，监听 `size_changed` 动态同步偶数尺寸 `SubViewport` 并 `1:1` 居中放置 `DisplayRect`；`register_as_default_pool_root == true` 时自动注册 `vfx_root`。另提供兼容非池化接口 `spawn_vfx(scene, world_pos, rot)`。
- **`PixelVFXWrapper`（`common/pixel_vfx_wrapper.gd`）**：局部 `128x128` 离屏容器，支持参与主世界 Y-Sort / Z-Index，接口 `spawn_local_vfx(scene)`。
- **`HitSparkVFX`（`common/hit_spark_vfx.gd`）**：继承 `GPUParticles2D`，用 `_process(delta)` 浮点倒计时等待 `lifetime / speed_scale + extra_tail_margin` 后回池。

### 3.2 `effects/great_fireball/` 豪火球之术
- **逻辑侧（主世界）**：`GreatFireball`（`Area2D`，`layer=2, mask=5`）与 `ForgingSpark`（`CharacterBody2D`，`layer=0, mask=1`）。对外信号：`exploded(hit_position, hit_target)`、`bounced(bounce_pos, normal)`。
- **视觉侧（`PixelVFXLayer.VFXRoot`）**：`GreatFireballVisual` 与 `ForgingSparkVisual`，无碰撞无光源，仅负责渲染；`GreatFireballVisual` 按 4 步顺序激活防止世界坐标粒子拉丝。
- **双路径兼容**：支持 `VFXPool.spawn_paired` 池化复用与单独 `F6` 打开 `.tscn` 预览（`_pool_managed == false` 时触发 `auto_launch` 并回退为本地子节点模式）。

## 4. 核心流程

### 4.1 配对出池与跨视口同步流
```text
demo_stage.gd -> VFXPool.spawn_paired(logic, visual, pos, dir, params)
  ├── _acquire(visual, vfx_root)   # 休眠态传入 data["visual"]
  └── _acquire(logic, world_root)  # GreatFireball.activate_from_pool(data)
        ├── _begin_launch_sequence()  # 归位 + 重置缩放/半径/状态
        ├── _bind_visual_sync()       # RemoteTransform2D 绑定视觉节点 + force_update_cache()
        ├── _visual.activate_from_pool() # 4 步防拉丝唤醒 Shader 与粒子
        └── set_deferred 启用碰撞 + call_deferred 开启 PointLight2D
```

### 4.2 豪火球生命周期状态机
```text
[LAUNCHING 0~0.20s] 嘴部锁喷 + 半径 6->16
  -> [FLYING] 0.20~0.29s 火流断离，纯椭圆飞行
       ├─ 超时(5.0s) / 超距(maxf(960, viewport_w+160)) -> [DESPAWNING] 静默收尾 -> pool_finished
       └─ body_entered / area_entered -> [EXPLODING]
            ├── 退回表面外侧 2.5px，归零 rotation = 0.0
            ├── 64 条 Layer 1 射线采样 occlusion_dists[64] -> _visual.trigger_explosion()
            ├── call_deferred("_spawn_forging_sparks") 生成 4~6 颗火星（±72° 扇形）
            └── 阶梯式爆闪衰减 -> 等待 max(explode_duration, 粒子寿命)+0.12s -> pool_finished
```

### 4.3 切图清理流
```text
vfx_root / world_root 触发 tree_exiting
  -> VFXPool._on_registered_root_exiting() -> 清空引用 -> _purge_for_root() 剔除子树节点并清理空桶
```

## 5. 关键设计决策、移植清单与验证

| # | 决策 | 原因（Why） | 红线 |
| :--- | :--- | :--- | :--- |
| 1 | 全局相机同步 `SubViewport` | 消除旋转/缩放粒子的斜像素且不裁切跨屏长拖尾 | 跨屏特效禁塞小局部画布 |
| 2 | 逻辑与视觉分离 | `PointLight2D` 与物理 `World2D` 无法跨 `SubViewport` | 禁将碰撞体/光源放入 `PixelVFXLayer` |
| 3 | `PRESET_TOP_LEFT` + 偶数 `ceil` + `1:1` 居中 | 兼容 `expand` 宽屏且消除奇数尺寸半像素抖动 | 禁改回 `Full Rect` 或去 `w += w & 1` |
| 4 | `register_as_default_pool_root` 开关 | 双层 `PixelVFXLayer` 共存时避免抢注默认池根 | 副层必须设为 `false` |
| 5 | 鸭子类型对象池 + 常驻场景树 | 零继承耦合、避免高频 `add_child`/`remove_child` | 禁强加基类或改为 `remove_child` |
| 6 | 视觉出池严格 4 步顺序 | 防止 `local_coords = false` 粒子从旧点拉丝 | 禁在归位前 `restart()` 粒子 |
| 7 | 爆炸归零 `rotation = 0.0` + 64 向射线 | 让 Shader `atan` 与世界射线角度 `1:1` 对齐防穿墙 | 禁在未归零旋转下采样遮挡 |
| 8 | `call_deferred` + 浮点倒计时 | 避免物理回调报错与 `await` 协程悬空 | 禁在物理回调同步造物理体 |

- **跨项目移植（不复制 `project.godot`）**：复制目标切片（剔除 `demo_stage.*`/`README.md`）与 `common/` → 注册 Autoload `VFXPool = res://common/vfx_pool.gd` → 重开工程重建 UID → 对齐物理层（`GreatFireball`: layer=2/mask=5/遮挡查 1；`ForgingSpark`: layer=0/mask=1）→ 确保场景有适当暗背景。
- **验证命令（PowerShell 5.1）**：`powershell -ExecutionPolicy Bypass -File tools\verify.ps1`（渲染/Shader/粒子/遮挡/对象池/路径改动追加 `-Vulkan`）。
