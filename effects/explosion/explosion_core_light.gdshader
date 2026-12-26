shader_type canvas_item;
render_mode blend_add;

// LightLayer (Add): flared sky-piercing core beam (summit + ground impact flares)
// & top-down cascading mushroom dome glow synced with cascade_progress.
// shape_mode: 0 = PillarCoreBeam, 1 = DomeCoreGlow.
#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int shape_mode : hint_range(0, 1) = 0;
uniform vec2 pixel_res = vec2(192.0, 170.0);
uniform float anim_time = 0.0;
uniform float fps_step : hint_range(4.0, 30.0) = 16.0;
uniform float rise_progress : hint_range(0.0, 1.0) = 1.0;
uniform float expand_progress : hint_range(0.0, 1.0) = 1.0;
uniform float cascade_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float beam_collapse : hint_range(0.0, 1.0) = 0.0;
uniform float scroll_speed = 3.2;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.55;
uniform float heat_shift : hint_range(-1.0, 1.0) = 0.0;
uniform vec2 domain_offset = vec2(0.0, 0.0);
uniform float glow_intensity : hint_range(0.0, 6.0) = 2.2;
uniform float light_strength : hint_range(0.0, 4.0) = 0.52;

void fragment() {
	if (dissolve_progress >= 0.999 || light_strength <= 0.001) {
		discard;
	}
	vec2 res = max(pixel_res, vec2(8.0));
	vec2 snapped_uv = pvfx_snap_uv(UV, res);
	float step_t = pvfx_step_time(anim_time, max(fps_step, 1.0));
	float turb_amp = clamp(noise_turbulence, 0.05, 1.4);

	float energy = 0.0;

	if (shape_mode == 0) {
		// Sky-piercing plasma column with flared ground impact & flared upper summit burst.
		float life = clamp(1.0 - beam_collapse, 0.0, 1.0);
		if (life <= 0.01) {
			discard;
		}
		float y_from_bottom = 1.0 - snapped_uv.y;
		float cx = abs(snapped_uv.x - 0.5) * 2.0;
		float jag = pvfx_value_noise(vec2(y_from_bottom * 14.0 - step_t * scroll_speed * 1.85, snapped_uv.x * 6.0) + domain_offset) - 0.5;
		float stria = pvfx_value_noise(vec2(cx * 18.0, y_from_bottom * 6.0 - step_t * scroll_speed * 2.6) + domain_offset * 0.5);

		float top_cap = rise_progress * (1.0 - dissolve_progress * 0.65);
		float floor_cut = 0.05 + (cx * cx) * 0.14;
		if (y_from_bottom < floor_cut || y_from_bottom > top_cap) {
			discard;
		}

		float base_flare = 0.14 * pow(clamp(1.0 - y_from_bottom * 3.8, 0.0, 1.0), 2.0);
		float summit_flare = 0.16 * pow(clamp((y_from_bottom - 0.68) / 0.32, 0.0, 1.0), 2.0);
		float beam_w = mix(0.22 + base_flare + summit_flare, 0.0, clamp(beam_collapse * 1.08, 0.0, 1.0)) + jag * 0.05 * turb_amp;
		if (beam_w <= 0.01 || cx > beam_w) {
			discard;
		}

		float rel = 1.0 - clamp(cx / max(beam_w, 0.001), 0.0, 1.0);
		energy = clamp(rel * (0.85 + stria * 0.30) * life * 1.12, 0.0, 1.0);
	} else {
		// Syncs with top-down mushroom cascade: summit flash -> sweeps into throat & fissures.
		float aspect = res.x / res.y;
		vec2 p = vec2((snapped_uv.x - 0.5) * 2.0 * aspect, (snapped_uv.y - 0.5) * 2.0);
		vec2 sp = p / max(expand_progress, 0.15);

		float top_to_bot = clamp((sp.y + 0.88) / 1.62, 0.0, 1.0);
		float tier_open = clamp((cascade_progress * 1.48 - top_to_bot * 0.82) / 0.44, 0.0, 1.0);
		if (tier_open <= 0.02) {
			discard;
		}
		float tier_ease = 1.0 - pow(1.0 - tier_open, 2.0);
		vec2 tp = vec2(sp.x / mix(0.28, 1.0, tier_ease), sp.y - mix(-0.24, 0.0, tier_open));

		float swirl_x = tp.x * 2.4 - sign(tp.x) * step_t * scroll_speed * 0.24;
		float swirl_y = tp.y * 2.6 + step_t * scroll_speed * (0.42 - min(abs(tp.x), 1.4) * 0.22);
		float cauli_n = pvfx_fbm3(vec2(swirl_x, swirl_y) + domain_offset);

		float summit_flash = clamp(1.0 - length(vec2(tp.x * 1.15, (tp.y + 0.44) * 1.45)) * 1.25, 0.0, 1.0)
			* clamp(1.0 - cascade_progress * 1.65, 0.0, 1.0);
		float throat = clamp(1.0 - length(vec2(tp.x * 1.18, (tp.y - 0.28) * 1.32)) * 1.12, 0.0, 1.0)
			* clamp(cascade_progress * 1.25, 0.15, 1.0);
		float ridge = clamp((cauli_n - 0.48) * (1.0 + turb_amp * 0.35), 0.0, 0.48)
			* step(length(vec2(tp.x * 0.78, tp.y + 0.04)), 1.08);
		float raw_e = max(max(throat * 0.96, summit_flash * 1.15), ridge) + heat_shift * 0.45 - dissolve_progress * 1.15;
		if (raw_e < 0.24 || tp.y > 0.56) {
			discard;
		}
		if (dissolve_progress > 0.20 && pvfx_dither_discard(clamp(1.0 - dissolve_progress, 0.0, 1.0), FRAGCOORD.xy)) {
			discard;
		}
		energy = clamp(raw_e, 0.0, 0.999);
	}

	float tier = floor(clamp(energy, 0.0, 0.999) * 3.0);
	if (tier <= 0.0) {
		discard;
	}
	float ramp_u = tier >= 2.0 ? 0.96 : 0.68;
	vec3 col = pvfx_sample_ramp(color_ramp, ramp_u, 5);
	float tier_weight = tier >= 2.0 ? 1.0 : 0.52;
	COLOR = vec4(col * max(glow_intensity, 0.4) * light_strength * tier_weight, 1.0);
}
