// Shared field math for GreatFireball Color & Light pixel shaders.
// Expects res://common/pixel_vfx.gdshaderinc to be included before this file.

float gf_compute_flight_heat(
	vec2 pos,
	float t,
	float flow_speed,
	float launch_progress,
	float nozzle_x,
	float jet_presence,
	float turb_scale,
	float seed_offset,
	sampler2D noise_tex
) {
	float hs = mix(0.30, 1.0, launch_progress);
	float bow_bend = 1.0 + smoothstep(-8.0, 26.0 * hs, pos.x) * 0.30;
	vec2 seed_uv = vec2(seed_offset * 0.17, seed_offset * 0.31);
	vec2 stream_uv1 = vec2(pos.x / 145.0 + t * 1.25 * flow_speed, (pos.y * bow_bend) / 42.0) + seed_uv;
	vec2 stream_uv2 = vec2(pos.x / 78.0 + t * 1.85 * flow_speed, (pos.y * bow_bend) / 28.0) + vec2(0.37, 0.61) - seed_uv * 0.7;

	float sn1 = texture(noise_tex, stream_uv1).r;
	float sn2 = texture(noise_tex, stream_uv2).r;
	float stream_n = sn1 * 0.62 + sn2 * 0.38;

	// C1 streamlined teardrop / comet SDF (~2.8:1 aspect ratio)
	float shoulder_x = -2.0 * hs;
	float max_r = 16.5 * hs;
	float wake_len = 66.0 * hs;
	float w = clamp((shoulder_x - pos.x) / max(wake_len, 4.0), 0.0, 1.0);

	float nose_ripple = (stream_n - 0.5) * 2.2 * turb_scale * hs;

	// Front dome: 1.65:1 elongated elliptical bow
	vec2 np = pos - vec2(shoulder_x, 0.0);
	np.x /= 1.65;
	float d_front = length(np) - (max_r + nose_ripple);

	// Wake: zero-slope shoulder transition with turbulence-scaled wave ribbons
	float wake_wave_y = ((sn1 - 0.5) * 7.5 * turb_scale * pow(w, 1.1)
		+ sin(pos.x * 0.11 + t * 12.0 + seed_offset * 3.1) * 2.0 * mix(0.45, 1.0, min(turb_scale, 1.5)) * w) * hs;
	float wake_r = max_r * pow(cos(w * 1.5707963), 1.15);
	float wake_ribbons = ((stream_n - 0.5) * 10.5 * turb_scale
		+ cos(abs(pos.y) * 0.34 - pos.x * 0.08 - t * 10.0 + seed_offset * 2.3) * 2.0 * min(turb_scale, 1.5))
		* smoothstep(0.0, 0.50, w) * hs;
	float shoulder_blend = nose_ripple * (1.0 - smoothstep(0.0, 0.25, w));
	float d_wake_y = abs(pos.y - wake_wave_y) - max(wake_r + wake_ribbons + shoulder_blend, 0.0);
	float d_wake_cap = (shoulder_x - wake_len) - pos.x;
	float d_wake = max(d_wake_y, d_wake_cap);

	float d_aero = (pos.x >= shoulder_x) ? d_front : d_wake;

	// Optional nozzle jet during launch & detach window
	float d_total = d_aero;
	float spine_mask = 0.0;
	if (jet_presence > 0.001) {
		float x_end = -4.0 * hs;
		float jet_len = max(x_end - nozzle_x, 4.0);
		float u = (pos.x - nozzle_x) / jet_len;
		float u_c = clamp(u, 0.0, 1.0);
		float jet_warp_y = (sn2 - 0.5) * 4.0 * turb_scale * u_c;
		float half_w = mix(1.8, 11.0 * hs, pow(u_c, 1.3)) * jet_presence;
		float d_jet_y = abs(pos.y - jet_warp_y) - half_w;
		float d_jet_cap = max((nozzle_x - pos.x) * 2.5, (pos.x - x_end) * 1.4);
		float d_jet = max(d_jet_y, d_jet_cap) + (1.0 - jet_presence) * 24.0;
		d_total = pvfx_smin(d_aero, d_jet, 6.5 * hs * jet_presence + 0.001);

		float spine_w = mix(2.0, 7.5 * hs, u_c) * jet_presence;
		spine_mask = (1.0 - smoothstep(0.0, max(spine_w, 0.5), abs(pos.y - jet_warp_y * 0.6)))
			* smoothstep(nozzle_x - 1.0, nozzle_x + 4.0, pos.x)
			* (1.0 - smoothstep(-6.0, 12.0 * hs, pos.x))
			* jet_presence;
	}

	float depth = clamp(-d_total / max(14.5 * hs, 3.5), -0.6, 1.0);
	float nose_boost = smoothstep(-6.0 * hs, 20.0 * hs, pos.x) * 0.22;
	float wake_cool = pow(w, 1.15) * 0.48;
	float stream_swirl = (stream_n - 0.5) * mix(0.22, 0.58, w) * turb_scale;

	return 0.16 + depth * 0.85 + nose_boost - wake_cool + stream_swirl + spine_mask * 0.42;
}

float gf_compute_explosion_heat(
	vec2 pos,
	float r_px,
	float exp_t,
	float use_occlusion,
	float max_r_norm,
	float turb_scale,
	float seed_offset,
	sampler2D noise_tex
) {
	float r_norm = r_px / 64.0;
	float ang = atan(pos.y, pos.x);
	vec2 radial = pos / (r_px + 6.0);
	vec2 nuv = pos / 112.0;
	vec2 seed_uv = vec2(seed_offset * 0.19, seed_offset * 0.29);

	float spike_turb = mix(0.35, 1.0, clamp(turb_scale, 0.0, 1.4));
	float ang_spikes = (sin(ang * 7.0 + 0.6 + seed_offset * 1.7) * 0.45
		+ cos(ang * 11.0 - 1.3 - seed_offset * 2.1) * 0.35
		+ sin(ang * 5.0 + 2.1 + seed_offset * 0.9) * 0.35) * spike_turb;
	float spike_env = 1.0 - smoothstep(0.08, 0.38, exp_t);

	float e_n1 = texture(noise_tex, nuv * 1.15 - radial * (exp_t * 0.85) + seed_uv).r;
	float e_n2 = texture(noise_tex, nuv * 2.25 - radial * (exp_t * 1.45) + vec2(0.37, 0.71) - seed_uv * 0.6).r;
	float turb = (e_n1 * 0.60 + e_n2 * 0.40 - 0.5) * 2.0 * turb_scale;
	float turb_ring = (e_n2 - 0.5) * 2.0 * turb_scale;

	float shock_r = mix(0.26, 0.94, pow(exp_t, 0.42));
	float shock_w = mix(0.16, 0.07, exp_t);
	float shock_d = abs(r_norm - shock_r) / max(shock_w, 0.03);
	float shock_fade = 1.0 - smoothstep(0.18, 0.68, exp_t);
	float shock_heat = (1.05 - shock_d + turb_ring * 0.45) * shock_fade;

	float core_r = mix(0.36, 0.78, pow(exp_t, 0.45)) + ang_spikes * 0.14 * spike_env;
	float core_d = r_norm / max(core_r, 0.01);
	float cavity = smoothstep(0.32, 0.85, exp_t) * (1.0 - smoothstep(0.0, 0.55, r_norm)) * 0.55;
	float core_cool = smoothstep(0.18, 1.0, exp_t) * 1.12 + smoothstep(0.86, 1.0, exp_t) * 0.45;
	float core_heat = 1.28 - core_d * 0.95 - cavity - core_cool + turb * 0.52;

	float heat = max(core_heat, shock_heat) - smoothstep(0.88, 1.0, r_norm) * 1.25;

	if (use_occlusion > 0.5) {
		float wall_kiss = step(max_r_norm, 0.95) * (1.0 - smoothstep(0.0, 0.14, max_r_norm - r_norm));
		heat += wall_kiss * 0.28 * (1.0 - smoothstep(0.45, 0.92, exp_t));
	}
	return heat;
}
