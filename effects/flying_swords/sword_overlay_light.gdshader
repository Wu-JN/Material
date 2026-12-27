shader_type canvas_item;
render_mode blend_add;

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform vec4 light_color : source_color = vec4(1.0);
uniform float light_strength = 0.85;
uniform float glow_intensity = 1.65;
uniform float anim_time = 0.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform int fx_mode = 0;
uniform float seed_offset = 0.0;

void fragment() {
	if (progress <= 0.0 || progress >= 1.0) {
		discard;
	}

	float st = pvfx_step_time(anim_time, 24.0);
	float intensity = 0.0;
	float alpha = 0.0;
	float ramp_t = 0.8;

	if (fx_mode == 0) {
		// Vertical condensing spirit beam with pointed spindle taper on 10x52 grid
		vec2 p = floor(UV * vec2(10.0, 52.0)) + 0.5 - vec2(5.0, 26.0);
		float half_h = mix(25.0, 21.0, progress);
		float half_w_mid = mix(4.2, 1.05, clamp(progress * 1.15, 0.0, 1.0));
		float ax = abs(p.x);
		float ay = abs(p.y);
		if (ay <= half_h) {
			float spindle = 1.0 - pow(clamp(ay / max(half_h, 1.0), 0.0, 1.0), 1.7);
			float local_hw = max(0.55, half_w_mid * spindle);
			if (ax <= local_hw) {
				bool solid_core = (ax <= max(0.85, local_hw * 0.42));
				float core = 1.0 - clamp(ax / max(local_hw, 0.5), 0.0, 1.0);
				float shimmer = 0.90 + 0.10 * sin(p.y * 0.55 - st * 18.0 + seed_offset * 6.0);
				float out_fade = (progress < 0.65) ? 1.0 : max(0.0, 1.0 - (progress - 0.65) / 0.35);
				alpha = clamp(out_fade * (solid_core ? 1.0 : (0.48 + 0.42 * core) * shimmer), 0.0, 1.0);
				intensity = solid_core ? 1.0 : 0.54;
				ramp_t = solid_core ? 0.98 : 0.62;
			}
		}
	} else if (fx_mode == 1) {
		// Sharp 4-point + minor diagonal pixel star glint on 22x22 grid
		vec2 p = floor(UV * vec2(22.0)) + 0.5 - vec2(11.0);
		float ax = abs(p.x);
		float ay = abs(p.y);
		float env = (progress < 0.28) ? pow(progress / 0.28, 0.55) : max(0.0, 1.0 - (progress - 0.28) / 0.72);
		float main_len = mix(2.0, 10.2, env);
		float diag_len = mix(1.0, 5.2, env);
		bool main_spike = (ax <= 0.6 && ay <= main_len) || (ay <= 0.6 && ax <= main_len);
		bool diag_spike = (abs(ax - ay) <= 0.6 && max(ax, ay) <= diag_len);
		bool center_box = (ax <= 1.6 && ay <= 1.6 && env > 0.2);
		if (main_spike || diag_spike || center_box) {
			float d = max(ax, ay);
			float falloff = 1.0 - clamp(d / max(main_len, 1.0), 0.0, 1.0);
			alpha = clamp(env * (center_box ? 1.0 : (main_spike ? 0.58 + 0.42 * falloff : 0.72 * falloff)), 0.0, 1.0);
			intensity = center_box ? 1.0 : (main_spike ? 0.84 : 0.58);
			ramp_t = center_box ? 0.99 : (main_spike ? 0.86 : 0.66);
		}
	} else if (fx_mode == 2) {
		// High-impact tapered diamond/crescent pixel cross slash on 48x48 grid
		vec2 p = floor(UV * vec2(48.0)) + 0.5 - vec2(24.0);
		float snap = min(1.0, progress / 0.12);
		float fade = (progress < 0.35) ? 1.0 : max(0.0, 1.0 - (progress - 0.35) / 0.65);
		float len_h = mix(6.0, 22.0, snap);
		float len_d = mix(5.0, 21.5, snap);

		float a1 = 0.61 + (pvfx_hash11(seed_offset + 1.3) - 0.5) * 0.28;
		float a2 = -0.52 + (pvfx_hash11(seed_offset + 4.7) - 0.5) * 0.26;
		vec2 r1 = vec2(p.x * cos(a1) - p.y * sin(a1), p.x * sin(a1) + p.y * cos(a1));
		vec2 r2 = vec2(p.x * cos(a2) - p.y * sin(a2), p.x * sin(a2) + p.y * cos(a2));

		// Tapered diamond blade profiles: 2.6px at center -> 0.6px needle tips at +-len
		float taper_h = 1.0 - clamp(abs(p.x) / max(len_h, 1.0), 0.0, 1.0);
		float w_h = mix(0.6, 2.6, pow(taper_h, 0.85));
		float taper_d1 = 1.0 - clamp(abs(r1.x) / max(len_d, 1.0), 0.0, 1.0);
		float w_d1 = mix(0.6, 2.5, pow(taper_d1, 0.85));
		float taper_d2 = 1.0 - clamp(abs(r2.x) / max(len_d * 0.88, 1.0), 0.0, 1.0);
		float w_d2 = mix(0.55, 2.1, pow(taper_d2, 0.90));

		bool hit_h = (abs(p.y) <= w_h && abs(p.x) <= len_h);
		bool hit_d1 = (abs(r1.y) <= w_d1 && abs(r1.x) <= len_d);
		bool hit_d2 = (abs(r2.y) <= w_d2 && abs(r2.x) <= len_d * 0.88);
		bool center_flash = (length(p) <= 3.6 && progress < 0.35);

		if (hit_h || hit_d1 || hit_d2 || center_flash) {
			float core = center_flash ? 1.0 : 0.0;
			if (hit_h) {
				core = max(core, 1.0 - abs(p.y) / max(w_h, 0.4));
			}
			if (hit_d1) {
				core = max(core, 0.96 - abs(r1.y) / max(w_d1, 0.4));
			}
			if (hit_d2) {
				core = max(core, 0.82 - abs(r2.y) / max(w_d2, 0.4));
			}
			bool is_hot = (core > 0.42) || center_flash;
			alpha = clamp(fade * (is_hot ? 1.0 : (0.55 + 0.45 * core)), 0.0, 1.0);
			intensity = is_hot ? 1.08 : 0.62;
			ramp_t = is_hot ? 0.99 : 0.72;
		}
	} else {
		// Sleek razor expanding pixel shockwave ring on 80x80 grid
		vec2 q = (floor(UV * vec2(80.0)) + 0.5) / 80.0;
		float dist = length(q - vec2(0.5)) * 2.0;
		float ease = 1.0 - pow(1.0 - progress, 2.2);
		float r_outer = mix(0.12, 0.94, ease);
		float r_inner = r_outer - 0.085;
		float thick_outer = mix(0.042, 0.020, progress);
		float thick_inner = 0.018;
		float fade = pow(1.0 - progress, 1.35);

		float d_out = abs(dist - r_outer);
		float d_in = abs(dist - r_inner);
		float fade_ring = 1.0 - smoothstep(0.45, 1.0, progress);
		if (d_out <= thick_outer) {
			float band = 1.0 - (d_out / max(thick_outer, 0.005));
			alpha = clamp(fade_ring * ((progress < 0.50) ? 1.0 : (0.72 + 0.28 * band)), 0.0, 1.0);
			intensity = mix(0.58, 0.78, step(0.42, band));
			ramp_t = mix(0.72, 0.99, step(0.42, band));
		} else if (r_inner > 0.08 && d_in <= thick_inner) {
			alpha = clamp(fade * 0.42, 0.0, 1.0);
			intensity = 0.38;
			ramp_t = 0.56;
		}
	}

	if (alpha <= 0.0 || (alpha < 0.999 && pvfx_dither_discard(alpha, FRAGCOORD.xy))) {
		discard;
	}

	vec3 ramp_col = pvfx_sample_ramp(color_ramp, ramp_t, ramp_steps);
	vec3 col = mix(ramp_col, light_color.rgb, 0.30) * intensity * 0.72;
	COLOR = vec4(col * light_strength * glow_intensity, 1.0);
}
