# Talisman Array (`effects/talisman_array/`)

2.5D pixel-art Daoist talisman array ("万符降魔阵") vertical slice built for Godot 4.8 Forward+ with strict logic/visual separation, deterministic seeds, and data-driven palette swapping.

## Timeline (3.55s total)
- **Stage 1 — `UNFOLD` (`0.00s ~ 0.60s`)**: Ground formation unfolds outward, ambient energy gathers, cast cue emits (`0.05s`), and world atmosphere dims toward the active palette tint.
- **Stage 2 — `RAIN` (`0.60s ~ 2.40s`)**: 68 rain talismans descend in deterministic phyllotaxis layout across the `184×92` elliptical zone, pulsing hit cues (`0.70s ~ 2.20s` every `0.25s`), sparks, and ground ripples.
- **Stage 3 — `DETONATE` (`2.40s ~ 2.84s`)**: Giant Master Talisman drops (`2.36s`), slams (`2.46s`, hitstop + shake + white flash), and detonates (`2.52s`, shockwave refraction + expanding spirit ring + burst particles).
- **Stage 4 — `DISSOLVE` (`2.84s ~ 3.55s`)**: Formation and cards burn away with Bayer-dithered edges, ash particles drift, atmosphere restores to `Color.WHITE`, and both pooled nodes recycle cleanly.

## Slice Files
| File | Role |
| :--- | :--- |
| `talisman_array_logic.gd` / `talisman_array.tscn` | Main-world `TalismanArrayLogic` node (`DamageArea` capsule matching the 2.5D ellipse, `FormationLight`, `DetonateLight`, `ScreenVFXLayer`). |
| `talisman_array_visual.gd` / `talisman_array_visual.tscn` | Offscreen `PixelVFXLayer` visual node driving shaders, `TalismanCardField`, and deterministic `GPUParticles2D`. |
| `talisman_card_field.gd` | `MultiMesh` controller for 68 rain cards, 1 giant Master Talisman, and 69 elliptical ground ripples. |
| `talisman_formation*.gdshader` / `talisman_formation_math.gdshaderinc` | Procedural ground formation Color (Mix) & Light (`blend_add`) shaders. |
| `talisman_card*.gdshader` / `talisman_card_math.gdshaderinc` | Procedural Daoist seal calligraphy Color & Light shaders with embed clipping and combustion dissolve. |
| `talisman_shockwave*.gdshader` | Expanding 2.5D spirit-fire shockwave ring Color & Light shaders. |
| `talisman_ripple_light.gdshader` | Ground contact elliptical ripple Light shader (`MultiMesh`). |
| `talisman_array_palette.tres` | Default 6-stop Daoist palette (`#1a0d12` → `#fff9de`, warm cinnabar/gold). |
| `talisman_array_timing.tres` | Single-source-of-truth `VFXTiming` and `VFXHitCue` array (10 cues). |

> All ground squash ratios (`VfxSpace.GROUND_Y_SCALE = 0.5`), ellipse radii, and Z-depths (`Z_GROUND_DECAL` / `Z_ENTITY_YSORT` / `Z_AIRBORNE` / `SCREEN_VFX_CANVAS_LAYER`) reference `res://common/vfx_space.gd`.

## Logic Contract (`TalismanArrayLogic`)
- **Signals**: `pool_finished(node)`, `phase_changed(phase)`, `targets_hit(targets, cue)`, `atmosphere_darken_requested(target_color, duration)`, `camera_zoom_requested(zoom_scale, duration)`, `camera_shake_requested(intensity, duration)`, `hitstop_requested(duration, time_scale)`, `hit_cue_requested(cue)`, `reset_environment_requested()`.
- **Pool params**: `position`, `seed`, `take`, `palette` (`VfxPalette`), `palette_preset` (`String`), `light_scale`, `speed_scale`, `flip`, `caster`, `visual`.
- **Public API**: `activate_from_pool(data)`, `deactivate_to_pool()`, `apply_palette(palette)` (`null` restores default), `interrupt_and_recycle()`, `get_active_visual()`, `get_current_phase()`, `get_elapsed_time()`.
- **Standalone preview**: If spawned without `data["visual"]` and not pool-managed, `TalismanArrayLogic` lazily instantiates `talisman_array_visual.tscn` as a child.
- **No `await` timers / no Input bindings**: Driven strictly via `_process(delta)` float timers and safe for pooling and hitstop.

## Palette Adaptation
- **Default Daoist (`talisman_array_palette.tres`)**: Warm cinnabar/gold glow, warm dimmed atmosphere, warm white flash (`Color(1.0, 0.96, 0.84)`), hit cues preserve default `skin` (`&"char"` / `&"holy"`).
- **Cool / Water (`res://common/palettes/palette_water.tres`)**: Automatically detected via `light_color.b > light_color.r + 0.15`; shifts atmosphere dimming to cool moonlit tint, flash color to icy cyan-white (`Color(0.84, 0.96, 1.0)`), and remaps `&"char"` / `&"holy"` target hit skins to `&"ice"`.
- **Live switching**: Calling `apply_palette(new_palette)` mid-cast updates lights, atmosphere tint, and the bound visual instance immediately without stale colors.

## Preview Controls (Unified Arena: `res://common/arena/vfx_arena.tscn`)
- Press **`[3]`** or click **`[3] Talisman`** in the top HUD toolbar.
- **Left Click / `[Space]` / `[Space] Cast`**: Cast at cursor (clamped via `VfxSpace.clamp_to_arena()`) or default target `(296, 218)`.
- **`[Tab]` / Palette button**: Cycle global palette (`Native` → `Fire` → `Water` → `Arcane`).
- **`[S]` / Seed button**: Cycle deterministic seeds (`1001`, `2026`, `101`, `777`, `4242`).
- **`[R]` / `[R] Reset`**: Interrupt all active effects immediately and reset actors/director.

## Integration & Export Checklist
1. Register `res://common/vfx_pool.gd` as Autoload `VFXPool` (if not already present) and copy `res://common/` (excluding `common/arena/` and `common/stage_actor/`).
2. Copy the entire `effects/talisman_array/` directory (contains production assets + `README.md` only).
3. Ensure your stage hosts a `PixelVFXLayer` (`sub_viewport.use_hdr_2d = true`) and registers `VFXPool.register_world_root(...)` and `VFXPool.register_vfx_root(...)`.
4. Prewarm and spawn with `VFXPool.spawn_paired(LOGIC_SCENE, VISUAL_SCENE, target_pos, Vector2.RIGHT, params)`, then bind stage signals via `director.bind_vfx_signals(logic_node)`.
5. Optionally connect `targets_hit` or implement `apply_hit_cue(cue: VFXHitCue, override_skin: StringName)` on enemy `Area2D` targets (collision layer bit 3 / value `4`).
