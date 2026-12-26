# common — 公共像素特效框架与对象池

本目录统一存放所有特效共用的底层基础设施：防斜像素（Mixels）`SubViewport` 渲染容器、全局泛型对象池 `VFXPool` 以及一次性粒子池化模板 `HitSparkVFX`。

## 文件清单

| 文件 | 全局名 / 类名 | 用途 |
| :--- | :--- | :--- |
| `vfx_pool.gd` | Autoload `VFXPool` | **全局泛型对象池**：按 `PackedScene` 分桶管理，支持配对逻辑/视觉节点生成、切图防野指针与幂等回收 |
| `pixel_vfx_layer.tscn` / `.gd` | `PixelVFXLayer` | **全局相机同步特效层**：用于跨屏飞行、带世界坐标长拖尾的特效，兼容 `Stretch Aspect = expand` |
| `pixel_vfx_wrapper.tscn` / `.gd` | `PixelVFXWrapper` | **局部 `SubViewport` 容器**：用于范围固定、需要参与主世界 Y-Sort / Z-Index 遮挡排序的原地特效 |
| `hit_spark_vfx.gd` | `HitSparkVFX` | **一次性像素粒子模板**：继承 `GPUParticles2D`，开箱接入 `VFXPool`（浮点倒计时，无 `await`） |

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
  - `func deactivate_to_pool() -> void`：入池休眠。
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

## 三个关键避坑点

1. **光照无法跨 `SubViewport` 传递**：放在 `SubViewport` 里的 `PointLight2D` 照不到主世界的角色和地面。请将 `PointLight2D` 留在主世界逻辑节点上。
2. **物理世界隔离**：`SubViewport` 默认拥有独立的 `World2D`，里面的 `Area2D` / `CharacterBody2D` 检测不到主世界碰撞体。推荐采用**逻辑与表现分离**——碰撞体留在主世界，仅把纯视觉节点放入 `PixelVFXLayer` 并用 `RemoteTransform2D` 或脚本同步坐标。
3. **必须关闭 `MSAA 2D`**：`SubViewport` 的 `msaa_2d` 必须为 `Disabled`（两个容器脚本均已在 `_ready()` 中强制锁定），否则边缘会产生半透明灰边。
