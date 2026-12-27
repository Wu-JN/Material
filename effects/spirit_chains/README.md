# Spirit Chains (`effects/spirit_chains/`)

Vertical-slice GPU pixel VFX skill: **7 interlocking spirit chains** emerge from seamless spatial fissure portals (3 low ground-bind chains + 4 angled sky-lock chains), pierce and lock the target, overload with pulsing golden core energy, and shatter outward from the center with sparks, debris, impact frames, and a radial shockwave.

## 4-Stage Timeline (`spirit_chains_timing.tres`)

- **Total span**: `3.15s` (`windup = 0.45`, `duration = 1.65`, `recovery = 1.05`, `fps = 30`, `loop = false`)
- **Stage 1 — Portal Open (`0.00s..0.45s`)**: Spatial fissure portals open; atmosphere darkens subtly; camera zooms to `1.03x`.
- **Stage 2 — Bind & Pierce (`0.45s..1.35s`)**: 3 ground chains (`lock 0.56s/0.62s/0.68s`) then 4 sky chains (`lock 0.78s/0.86s/0.94s/1.02s`) launch and lock across the torso, firing `bind_ground`, `pierce_sky`, and `lock_complete` hit cues plus ground impact ripple rings.
- **Stage 3 — Overload (`1.35s..2.10s`)**: Camera zooms to `1.07x`, `overload` cue fires at `1.75s`, chain filaments and core glow ramp smoothly.
- **Stage 4 — Shatter & Recover (`2.10s..3.15s`)**: `shatter` cue at `2.10s` triggers 2 real-frame impact inversion, white flash, screen shockwave, center-out Bayer chain break, and debris/spark bursts; atmosphere/zoom recover and the paired pool instances recycle at `3.15s`.

## File Layout

| File | Role |
|---|---|
| `spirit_chain.gdshader` | Mix Color layer: tip-quantized interlocking O-link / I-link chains, metallic bevels, `depth_shade`, pulse boost, center-out Bayer shatter dissolve (no `hdr_scale`). |
| `spirit_chain_light.gdshader` | Additive Light layer: matching geometry/dissolve mask rendering only pulse core, `lock_flash`, overload filament, and shatter-edge glint. |
| `space_ripple.gdshader` | Mix Color layer: seamless Cartesian `unit_dir` noise spatial fissures and ground-impact ellipse rings (zero `atan()`, no `hdr_scale`). |
| `space_ripple_light.gdshader` | Additive Light layer: glowing portal rim, concentric expanding pixel ripple rings, and launch/impact/overload energy eye (zero `atan()`). |
| `spirit_spear.gdshader` | Mix Color layer: 16x10 rear-barbed diamond-lance spearhead (+X) with 1px darkest outline, upper/lower metallic bevels, luminous spine, and Bayer shatter dissolve (no `hdr_scale`). |
| `spirit_chains_palette.tres` | Celestial Obsidian-Gold 6-stop `Constant` `VfxPalette` (`#14101c`, `#3b2d18`, `#8c621c`, `#dba22e`, `#ffe87a`, `#fffce8`) with reversed `particle_gradient`. |
| `spirit_chains_timing.tres` | `VFXTiming` resource with 9 `VFXHitCue` anchors (`cast`, `bind_ground` x2, `pierce_sky` x3, `lock_complete`, `overload`, `shatter`). |
| `spirit_chains_layout.gd` | Deterministic layout builder (`SpiritChainsLayout.build`) seeded via `VFXSeed` producing 3 ground + 4 sky chain specs. |
| `chain_unit.tscn` / `chain_unit.gd` | Reusable single-chain visual unit pairing `spirit_chain`, `spirit_chain_light`, and `spirit_spear`. |
| `spirit_chains_visual.tscn` / `spirit_chains_visual.gd` | Off-screen `PixelVFXLayer` visual slice owning 7 portals, 7 chains, 4 impact rings, and fixed-seed debris/spark bursts. |
| `spirit_chains.tscn` / `spirit_chains_logic.gd` | World-space logic slice owning `DamageArea`, `GroundLight`, `CoreLight`, `ScreenVFXLayer`, and the 4-stage FSM. |

## Node Layers & Rendering Rules

- **Main World (`SpiritChainsLogic`)**: `Area2D` (`DamageArea`, `collision_mask = 4`), `PointLight2D` (`GroundLight`, `CoreLight`), and `ScreenVFXLayer` (`layer = 50`).
- **Off-screen `PixelVFXLayer` (`SpiritChainsVisual`)**: Pure Mix/Add shaders and `GPUParticles2D` (`texture_filter = 1` Nearest, `use_fixed_seed = true`).
- All shaders use explicit `uniform float anim_time = 0.0;` (zero built-in `TIME`), zero `atan()`, zero hardcoded RGB hues, and zero external PNG textures.

## Pool Contract & Arena Integration

- Spawn paired via `VFXPool.spawn_paired(CHAINS_LOGIC, CHAINS_VISUAL, grounded, Vector2.RIGHT, data)`.
- Accepted `data` keys: `caster`, `target_pos`, `palette` (`VfxPalette`), `seed` (`int`), `light_scale` (`float`), `flip` (`bool`), `speed_scale` (`float`).
- Prewarm in arena: `VFXPool.prewarm(CHAINS_LOGIC, 2, false)` and `VFXPool.prewarm(CHAINS_VISUAL, 2, true)`.
- Registered in `common/arena/vfx_arena.tscn` as slot **`[5]Chain`** (`KEY_5`, demo methods `demo_cast_spirit_chains()` / `demo_cast_spirit_chains_water()`).

## Palette, Seed, Timing & Portability

- **Palette swapping**: Pass any `VfxPalette` via `data["palette"]` or `apply_palette(palette)` to recolor all shaders, particles, and lights without editing shader code.
- **Deterministic seeding**: Layout, impact sparks, and shatter bursts derive independent RNG streams from `VFXSeed.create_rng(base_seed, tag)`.
- **Timing source**: Hit cues and stage durations originate from `spirit_chains_timing.tres`.
- **Portability**: Self-contained vertical slice using only `./` relative script preloads and `res://common/` infrastructure. Remove `common/arena/` and `common/stage_actor/` when exporting into a production game project.
