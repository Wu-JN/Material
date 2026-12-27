shader_type canvas_item;
render_mode blend_add, unshaded;

// Additive Light layer shader for spatial fissure portals and impact ripple rings.
// Uses Cartesian unit_dir periodic noise (zero atan() seams) and explicit anim_time.

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform vec2 canvas_size = vec2(64.0, 48.0);
uniform vec2 ellipse_radii = vec2(26.0, 13.0);
uniform float tilt_rad = 0.0;
uniform float open_progress = 0.0;
uniform float pulse_boost = 0.0;
uniform float seed_offset = 0.0;
uniform float is_impact_ring = 0.0;
uniform float noise_turbulence = 0.35;

uniform vec4 light_color : source_color = vec4(1.0);
uniform float light_strength = 1.0;
uniform float glow_intensity = 1.6;

vec3 srl_ramp(int idx) {
	int safe_steps = max(ramp_steps, 1);
	int cidx = clamp(idx, 0, safe_steps - 1);
	return pvfx_sample_ramp(color_ramp, (float(cidx) + 0.5) / float(safe_steps), safe_steps);
}

void fragment() {
	float open_c = clamp(open_progress, 0.0, 1.0);
	if (open_c <= 0.01) {
		discard;
	}

	vec2 px = pvfx_pixel_pos(UV, canvas_size, canvas_size * 0.5);
	float ct = cos(tilt_rad);
	float st = sin(tilt_rad);
	vec2 px_rot = vec2(ct * px.x + st * px.y, -st * px.x + ct * px.y);

	vec2 safe_radii = max(ellipse_radii * max(open_c, 0.001), vec2(0.001));
	vec2 p_norm = px_rot / safe_radii;
	float r = length(p_norm);
	vec2 unit_dir = p_norm / max(r, 0.0001);

	float t_step = pvfx_step_time(anim_time, 15.0);
	float n = pvfx_fbm3(unit_dir * 2.4 + vec2(r * 1.8 - t_step * 1.6, seed_offset));
	float grad_len = max(length(unit_dir / safe_radii), 0.0001);
	float p_boost = clamp(pulse_boost, 0.0, 1.0);

	float energy = 0.0;
	int color_idx = max(ramp_steps - 2, 0);

	if (is_impact_ring >= 1.5) {
		// Razor-tapered 8-point pixel starburst (cardinals + 45-deg X-chain rays) + compact core
		float ax = abs(p_norm.x);
		float ay = abs(p_norm.y);
		float ray_h = pow(max(0.0, 1.0 - ax), 1.65) * exp(-ay * 5.8);
		float ray_v = pow(max(0.0, 1.0 - ay), 1.65) * exp(-ax * 5.8);
		float d1 = abs(p_norm.x + p_norm.y) * 0.7071;
		float d2 = abs(p_norm.x - p_norm.y) * 0.7071;
		float diag_a = pow(max(0.0, 1.0 - d1 * 1.38), 1.75) * exp(-d2 * 6.8) * 0.82;
		float diag_b = pow(max(0.0, 1.0 - d2 * 1.38), 1.75) * exp(-d1 * 6.8) * 0.82;
		float spikes = max(max(ray_h, ray_v), max(diag_a, diag_b));
		float core = max(0.0, 1.0 - (ax + ay) * 2.05);
		float pulse_k = 0.85 + 0.15 * sin(t_step * 24.0 + seed_offset * 3.7);
		float open_fade = smoothstep(0.0, 0.12, open_c);
		energy = max(spikes * (0.72 + p_boost * 0.45), core * (0.80 + p_boost * 0.55)) * pulse_k * open_fade;
		if (core > 0.42 || spikes > 0.58) {
			color_idx = ramp_steps - 1;
		}
	} else if (is_impact_ring >= 0.5) {
		float jag = (n - 0.5) * noise_turbulence * 0.14;
		float r_j = r + jag;
		float rim_px = (r_j - 1.0) / grad_len;

		float life_fade = clamp((1.0 - open_c) * 2.0, 0.0, 1.0) * smoothstep(0.0, 0.08, open_c);
		float core_band = 1.0 - smoothstep(0.0, 1.45, abs(rim_px + 0.5));
		energy = core_band * life_fade * (0.75 + p_boost * 0.55);
		if (core_band > 0.6) {
			color_idx = ramp_steps - 1;
		}
	} else {
		float jag = (n - 0.5) * noise_turbulence * 0.24;
		float r_j = r + jag;
		float rim_px = (r_j - 1.0) / grad_len;

		// Crisp 1-2px glowing portal rim
		float rim_glow = (rim_px >= -1.8 && rim_px <= 0.8) ? 1.0 : 0.0;

		// Concentric expanding pixel ripple rings
		float ring_phase = fract(r * 2.6 - t_step * 1.8 + n * 0.35);
		float ring_mask = (r_j < 0.96 && ring_phase < 0.18) ? (0.45 + p_boost * 0.45) : 0.0;

		// Launch / impact / overload energy eye
		float eye_r = 0.24 + p_boost * 0.16;
		float eye_glow = (r_j < eye_r) ? (1.0 - r_j / max(eye_r, 0.01)) * (0.30 + p_boost * 0.95) : 0.0;

		float open_fade = smoothstep(0.0, 0.25, open_c);
		energy = max(max(rim_glow * (0.65 + p_boost * 0.45), ring_mask), eye_glow) * open_fade;

		if (eye_glow > 0.45 || (rim_glow > 0.5 && p_boost > 0.35)) {
			color_idx = ramp_steps - 1;
		}
	}

	if (energy < 0.08 || pvfx_dither_discard(clamp(energy * 1.25, 0.0, 1.0), FRAGCOORD.xy)) {
		discard;
	}

	float gain = clamp(light_strength, 0.0, 2.5) * clamp(glow_intensity * 0.42, 0.0, 1.15);
	vec3 ramp_col = srl_ramp(color_idx);
	vec3 out_rgb = min(mix(ramp_col * light_color.rgb, ramp_col, 0.45) * energy * gain, vec3(0.95));

	if (max(out_rgb.r, max(out_rgb.g, out_rgb.b)) < 0.05) {
		discard;
	}

	COLOR = vec4(out_rgb, 1.0);
}
