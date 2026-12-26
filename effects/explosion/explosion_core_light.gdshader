shader_type canvas_item;
render_mode blend_add;

// LightLayer (Add): initial collapsing core beam + restrained Bayer-dithered HDR highlight
// strictly inside the hottest inner fire chamber (smoke & bounce pixels fully discarded).
#include "res://common/pixel_vfx.gdshaderinc"
#include "explosion_cloud_field.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform vec2 pixel_res = vec2(320.0, 220.0);
uniform float anim_time = 0.0;
uniform float fps_step : hint_range(4.0, 30.0) = 16.0;
uniform float rise_progress : hint_range(0.0, 1.0) = 1.0;
uniform float cascade_progress : hint_range(0.0, 1.0) = 1.0;
uniform float surge_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float beam_collapse : hint_range(0.0, 1.0) = 0.0;
uniform float scroll_speed = 1.8;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.55;
uniform float heat_shift : hint_range(-1.0, 1.0) = 0.0;
uniform vec2 domain_offset = vec2(0.0, 0.0);
uniform float glow_intensity : hint_range(0.0, 6.0) = 2.2;
uniform float light_strength : hint_range(0.0, 4.0) = 0.36;

void fragment() {
	if (dissolve_progress >= 0.999 || light_strength <= 0.001) {
		discard;
	}
	vec2 res = max(pixel_res, vec2(8.0));
	vec2 snapped_uv = pvfx_snap_uv(UV, res);
	float step_t = pvfx_step_time(anim_time, max(fps_step, 1.0));
	float aspect = res.x / max(res.y, 1.0);
	float y_up = 1.0 - snapped_uv.y;
	vec2 q = vec2((snapped_uv.x - 0.5) * 2.0 * aspect, y_up);
	float bayer = pvfx_bayer4(FRAGCOORD.xy) - 0.5;

	vec3 glow_col = vec3(0.0);
	float has_glow = 0.0;

	// 1) Initial sky-piercing plasma core beam collapsing cleanly inside rising fireball head.
	float age = clamp(step_t, 0.0, 4.5) + rise_progress * 0.05;
	float beam_top = clamp(min(rise_progress * 0.86, cloud_head_y(age) + 0.01), 0.14, 0.84);
	if (beam_collapse < 0.98 && y_up >= 0.05 && y_up <= beam_top) {
		float life = clamp(1.0 - beam_collapse, 0.0, 1.0);
		float jag = pvfx_value_noise(vec2(q.y * 12.0 - step_t * scroll_speed * 2.6, q.x * 5.0) + domain_offset) - 0.5;
		float top_taper = clamp((beam_top - y_up) / 0.15, 0.0, 1.0);
		float base_flare = 0.14 * pow(clamp((0.28 - y_up) / 0.24, 0.0, 1.0), 2.0);
		float summit_flare = 0.12 * pow(clamp((y_up - 0.58) / 0.22, 0.0, 1.0), 2.0);
		float half_w = (mix(0.16 + base_flare + summit_flare, 0.0, clamp(beam_collapse * 1.08, 0.0, 1.0)) + jag * 0.04) * sqrt(top_taper);
		if (half_w > 0.01 && abs(q.x) < half_w) {
			float rel = 1.0 - clamp(abs(q.x) / half_w, 0.0, 1.0);
			float b_val = rel * life * top_taper * 1.18 + bayer * 0.18;
			if (b_val >= 0.42) {
				glow_col = pvfx_sample_ramp(color_ramp, b_val >= 0.78 ? 0.96 : 0.74, 5) * (b_val >= 0.78 ? 0.95 : 0.52);
				has_glow = 1.0;
			}
		}
	}

	// 2) Restrained Bayer-dithered HDR core highlight strictly inside hottest inner fire chamber.
	float fire_density = 0.0;
	float smoke_shade = 0.0;
	float warm_bounce = 0.0;
	if (cloud_eval_field(
		snapped_uv, res, step_t,
		rise_progress, cascade_progress, surge_progress, dissolve_progress, beam_collapse,
		scroll_speed, noise_turbulence, heat_shift, domain_offset,
		fire_density, smoke_shade, warm_bounce
	)) {
		float f_val = fire_density + bayer * 0.16;
		if (f_val >= 0.76) {
			if (dissolve_progress <= 0.58 || !pvfx_dither_discard(clamp((1.0 - dissolve_progress) * 2.45, 0.0, 1.0), FRAGCOORD.xy)) {
				bool is_core = f_val >= 0.88;
				float birth_guard = mix(0.72, 1.0, smoothstep(0.0, 0.25, step_t));
				vec3 f_col = pvfx_sample_ramp(color_ramp, is_core ? 0.96 : 0.74, 5) * (is_core ? 0.85 : 0.48) * birth_guard;
				glow_col = max(glow_col, f_col);
				has_glow = 1.0;
			}
		}
	}

	if (has_glow < 0.5) {
		discard;
	}
	COLOR = vec4(glow_col * max(glow_intensity, 0.4) * light_strength, 1.0);
}
