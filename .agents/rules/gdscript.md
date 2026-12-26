---
trigger: glob
globs: "*.gd"
description: "Godot 4.8 GDScript 2.0 静态类型、信号、节点引用、逻辑视觉分离与对象池编码规范"
---

# GDScript 2.0 编码与架构规范

## 1. 静态类型与代码结构
- **全量显式类型**：所有变量、函数参数、返回值、信号参数必须显式标注类型；数组优先使用类型化写法 `Array[T]`；除动态字典或 Shader 参数外禁止无类型 `Variant`。
- **单文件体积**：单脚本建议不超过 **500 行**；超过时按职责拆分（如状态机/物理逻辑 vs 遮挡与辅助计算 vs 纯视觉表现）。
- **声明顺序**：`class_name` → `extends` → `signal` → `enum` → `const` → `@export` → `@onready` → 私有成员 `_var` → 生命周期方法（`_ready`/`_exit_tree`/`_process`/`_physics_process`） → 公共 API → 私有方法 `_func`。
- **Autoload 禁令**：`common/vfx_pool.gd` 已在 `project.godot` 注册为 Autoload `VFXPool`，**严禁**在该脚本内声明 `class_name VFXPool`。

## 2. 路径与资源隔离
- **切片内相对路径**：同一垂直切片（如 `effects/great_fireball/`）内的脚本、场景、Shader 与自用像素贴图/精灵表均就近存放在切片目录内；`.gd` 必须使用 `preload("./...")`（场景内优先保留 `uid://`），**严禁**硬编码自身绝对路径（如 `res://effects/<slice>/...`）。
- **像素渲染锁定**：程序化与外部像素贴图节点（含 `Sprite2D`、`AnimatedSprite2D`、`ColorRect`、粒子与 Shader 采样器）均须显式锁定 `Nearest`（`TEXTURE_FILTER_NEAREST` / `filter_nearest`）。
- **公共依赖**：跨目录共享基础设施统一引用 `res://common/...`。
- **资源隔离**：多实例共用的 `ShaderMaterial` 与碰撞形状（如 `CircleShape2D`）必须在 `_ready()` 中 `.duplicate()` 或开启 `Local to Scene`。
- **输入隔离**：核心特效/业务脚本禁止绑定自定义 Input Map；输入仅在 `demo_stage.gd` 等演示入口处理。

## 3. 节点引用规范
- **静态子节点**：统一使用 `@onready var node_name: SpecificType = $NodePath`。
- **动态与跨树引用**：使用前必须检查 `is_instance_valid(node)`，防止切图或回收后出现 `Previously freed` 报错。
- **热路径禁止查找**：禁止在 `_process` / `_physics_process` 中调用 `get_node()`、`$` 或 `get_first_node_in_group()`。

## 4. 信号与生命周期规范
- **强类型信号**：使用 Godot 4 语法 `signal foo(arg: Type)`、`foo.emit(arg)`、`foo.connect(cb)`。
- **对象池防重复连接**：`VFXPool` 复用节点会反复返回同一实例；调用方每次连接信号前必须判重：
  ```gdscript
  if is_instance_valid(node) and not node.sig.is_connected(cb):
      node.sig.connect(cb)
  ```
- **容器退出监听**：监听 `tree_exiting` 时使用 `CONNECT_ONE_SHOT` 并在重绑时先断开旧回调。
- **禁止池化协程悬空**：池化节点内严禁使用 `await get_tree().create_timer(...)`；改用 `_process(delta)` 浮点倒计时驱动回收。

## 5. 逻辑与视觉分离、物理安全与对象池协议
- **分层原则**：碰撞体（`Area2D` / `CharacterBody2D`）与 `PointLight2D` 留在主世界；需要防斜像素的纯视觉（Shader / `GPUParticles2D` / `Sprite2D` / `AnimatedSprite2D` / `_draw()`）放入 `PixelVFXLayer` 离屏 `SubViewport`（需要参与主世界 Y-Sort / Z-Index 的原地特效使用 `PixelVFXWrapper`），通过 `RemoteTransform2D` 或脚本同步坐标。
- **物理回调安全**：在 `_on_body_entered` / `_on_area_entered` 等物理回调内修改碰撞开关或增删物理体，必须使用 `set_deferred(...)` 或 `call_deferred(...)`。
- **鸭子类型入池协议**：实现 `signal pool_finished(node: Node)`、`func activate_from_pool(data: Dictionary) -> void`、`func deactivate_to_pool() -> void`；支持 `F6` 独立预览的 `auto_launch` 在 `_ready()` 必判 `not get_meta(&"_pool_managed", false)`。
- **视觉出池 4 步防拉丝顺序**：① 先归位并重置旋转/缩放 → ② 重置动态 Shader uniform → ③ 恢复 `visible` / `process_mode` → ④ 对粒子调用 `restart()` 与 `emitting = true`。
- **Shader 显式时钟禁裸 `TIME`**：特效 Shader（含 `.gdshaderinc`）禁止直接读取内置 `TIME`；统一声明 `uniform float anim_time = 0.0;` 并由 GDScript 驱动，确保顿帧与联系表定格截帧时画面严格同步冻结。
- **确定性粒子种子**：所有特效 `GPUParticles2D` 必须开启 `use_fixed_seed = true` 并通过 `VFXSeed`（`res://common/vfx_seed.gd`）派生确定性种子；Light Twin 发光孪生粒子通过元数据 `&"twin_of"` 与主粒子共享完全一致的种子。
