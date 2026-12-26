shader_type canvas_item;
render_mode unshaded;

// 必须传入 Seamless = true 的 NoiseTexture2D（FastNoiseLite）
uniform sampler2D noise_tex : repeat_enable, filter_nearest;

// 非对称像素画布（176x128，参考原点 (112, 64)）
// 左侧留出 112px 容纳流线尾流与发射火流，四周 64px 容纳 128px 直径的重型爆炸
uniform vec2 canvas_size = vec2(176.0, 128.0);
uniform vec2 origin_px = vec2(112.0, 64.0);

// 抽帧帧率（16 FPS 保持像素动画翻滚感；设为 0 则关闭抽帧）
uniform float anim_fps : hint_range(0.0, 60.0, 1.0) = 16.0;

// 阶段驱动参数（由 GDScript 控制）
uniform float launch_progress : hint_range(0.0, 1.0) = 1.0;  // 0.0=初喷小火团 -> 1.0=成型椭圆流线火球
uniform float nozzle_x : hint_range(-108.0, -8.0) = -14.0;   // 喷口局部 X（仅发射期可见）
uniform float jet_presence : hint_range(0.0, 1.0) = 0.0;     // 1.0=嘴部喷射火流 -> 0.0=纯椭圆流线飞行态
uniform float explode_progress : hint_range(0.0, 1.0) = 0.0; // 0.0=未爆炸 -> 1.0=重型爆裂消散
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;     // >0.5 时触发硬白黄闪光

// 64 向极坐标射线遮挡表（方案二：物理感知爆炸裁剪，0=关闭，1=启用）
uniform float use_occlusion = 0.0;
uniform float occlusion_dists[64];

// 形态与流动参数
uniform float flow_speed : hint_range(0.0, 6.0) = 1.35;
uniform float alpha_cutoff : hint_range(0.05, 0.5) = 0.15;

// 5 色阶配色方案（由内到外严格硬切换）
uniform vec4 color_core   : source_color = vec4(1.000, 0.969, 0.839, 1.0); // #FFF7D6 核心白黄
uniform vec4 color_yellow : source_color = vec4(1.000, 0.800, 0.200, 1.0); // #FFCC33 亮黄
uniform vec4 color_orange : source_color = vec4(1.000, 0.400, 0.102, 1.0); // #FF661A 炽橙
uniform vec4 color_red    : source_color = vec4(0.702, 0.106, 0.106, 1.0); // #B31B1B 暗红
uniform vec4 color_smoke  : source_color = vec4(0.169, 0.106, 0.118, 1.0); // #2B1B1E 黑烟

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.001), 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

void fragment() {
	// 1. 等比像素坐标量化（取像素中心 +0.5）
	vec2 px = floor(UV * canvas_size) + 0.5;
	vec2 pos = px - origin_px;
	float r_px = length(pos);
	vec2 radial = pos / (r_px + 6.0);
	vec2 nuv = pos / 112.0;

	// 2. 抽帧时间量化
	float t = (anim_fps > 0.0) ? floor(TIME * anim_fps) / anim_fps : TIME;

	float heat = 0.0;

	if (explode_progress <= 0.001) {
		// 3. 沿飞行方向拉伸更修长的各向异性滑流噪声（绕椭圆鼻尖弯曲后掠）
		float hs = mix(0.30, 1.0, launch_progress);
		float bow_bend = 1.0 + smoothstep(-8.0, 26.0 * hs, pos.x) * 0.30;
		vec2 stream_uv1 = vec2(pos.x / 145.0 + t * 1.25 * flow_speed, (pos.y * bow_bend) / 42.0);
		vec2 stream_uv2 = vec2(pos.x / 78.0 + t * 1.85 * flow_speed, (pos.y * bow_bend) / 28.0) + vec2(0.37, 0.61);

		float sn1 = texture(noise_tex, stream_uv1).r;
		float sn2 = texture(noise_tex, stream_uv2).r;
		float stream_n = sn1 * 0.62 + sn2 * 0.38;

		// 4. 更偏椭圆、修长的 C1 连续流线型水滴/彗星体 SDF（约 2.8:1 长宽比）
		float shoulder_x = -2.0 * hs;
		float max_r = 16.5 * hs;
		float wake_len = 66.0 * hs;
		float w = clamp((shoulder_x - pos.x) / max(wake_len, 4.0), 0.0, 1.0);

		float nose_ripple = (stream_n - 0.5) * 2.2 * hs;

		// 前端：1.65:1 椭圆修长迎风穹顶（紧致破风，无凸起杂瘤）
		vec2 np = pos - vec2(shoulder_x, 0.0);
		np.x /= 1.65;
		float d_front = length(np) - (max_r + nose_ripple);

		// 后端：肩部零斜率平滑衔接，更饱满的椭圆收尖与收束尾流摆动
		float wake_wave_y = ((sn1 - 0.5) * 7.5 * pow(w, 1.1) + sin(pos.x * 0.11 + t * 12.0) * 2.0 * w) * hs;
		float wake_r = max_r * pow(cos(w * 1.5707963), 1.15);
		float wake_ribbons = ((stream_n - 0.5) * 10.5 + cos(abs(pos.y) * 0.34 - pos.x * 0.08 - t * 10.0) * 2.0)
		                   * smoothstep(0.0, 0.50, w) * hs;
		float shoulder_blend = nose_ripple * (1.0 - smoothstep(0.0, 0.25, w));
		float d_wake_y = abs(pos.y - wake_wave_y) - max(wake_r + wake_ribbons + shoulder_blend, 0.0);
		float d_wake_cap = (shoulder_x - wake_len) - pos.x;
		float d_wake = max(d_wake_y, d_wake_cap);

		float d_aero = (pos.x >= shoulder_x) ? d_front : d_wake;

		// 5. 短暂的发射高压火流（jet_presence == 0 时完全跳过，零残留嘴部尖刺）
		float d_total = d_aero;
		float spine_mask = 0.0;
		if (jet_presence > 0.001) {
			float x_end = -4.0 * hs;
			float jet_len = max(x_end - nozzle_x, 4.0);
			float u = (pos.x - nozzle_x) / jet_len;
			float u_c = clamp(u, 0.0, 1.0);
			float jet_warp_y = (sn2 - 0.5) * 4.0 * u_c;
			float half_w = mix(1.8, 11.0 * hs, pow(u_c, 1.3)) * jet_presence;
			float d_jet_y = abs(pos.y - jet_warp_y) - half_w;
			float d_jet_cap = max((nozzle_x - pos.x) * 2.5, (pos.x - x_end) * 1.4);
			float d_jet = max(d_jet_y, d_jet_cap) + (1.0 - jet_presence) * 24.0;
			d_total = smin(d_aero, d_jet, 6.5 * hs * jet_presence + 0.001);

			float spine_w = mix(2.0, 7.5 * hs, u_c) * jet_presence;
			spine_mask = (1.0 - smoothstep(0.0, max(spine_w, 0.5), abs(pos.y - jet_warp_y * 0.6)))
			           * smoothstep(nozzle_x - 1.0, nozzle_x + 4.0, pos.x)
			           * (1.0 - smoothstep(-6.0, 12.0 * hs, pos.x))
			           * jet_presence;
		}

		// 6. 符合物理空气动力学的温度场（按修长椭圆半径等比缩放色阶厚度）
		float depth = clamp(-d_total / max(14.5 * hs, 3.5), -0.6, 1.0);
		float nose_boost = smoothstep(-6.0 * hs, 20.0 * hs, pos.x) * 0.22;
		float wake_cool = pow(w, 1.15) * 0.48;
		float stream_swirl = (stream_n - 0.5) * mix(0.22, 0.58, w);

		heat = 0.16 + depth * 0.85 + nose_boost - wake_cool + stream_swirl + spine_mask * 0.42;
	} else {
		// --- 阶段 3：物理感知重型爆裂（64 向极坐标射线遮挡 + 星芒刺 + 双层爆芯/激波环） ---
		float exp_t = explode_progress;
		float r_norm = r_px / 64.0;
		float ang = atan(pos.y, pos.x);

		// 先按 64 向世界射线遮挡表裁剪墙后与地下像素
		float max_r_norm = 1.0;
		if (use_occlusion > 0.5) {
			float norm_ang = (ang + PI) / TAU;
			float fidx = norm_ang * 64.0 - 0.5;
			int i0 = int(mod(floor(fidx), 64.0));
			int i1 = (i0 + 1) % 64;
			float frac = fract(fidx);
			max_r_norm = mix(occlusion_dists[i0], occlusion_dists[i1], frac);
			if (r_norm > max_r_norm) {
				discard;
			}
		}

		// 撞击初段的锐利星芒尖刺（0.0 -> 0.38 迅速炸开）
		float ang_spikes = sin(ang * 7.0 + 0.6) * 0.45
		                 + cos(ang * 11.0 - 1.3) * 0.35
		                 + sin(ang * 5.0 + 2.1) * 0.35;
		float spike_env = 1.0 - smoothstep(0.08, 0.38, exp_t);

		// 双层径向翻滚噪声（保持连贯大块爆炸云）
		float e_n1 = texture(noise_tex, nuv * 1.15 - radial * (exp_t * 0.85)).r;
		float e_n2 = texture(noise_tex, nuv * 2.25 - radial * (exp_t * 1.45) + vec2(0.37, 0.71)).r;
		float turb = (e_n1 * 0.60 + e_n2 * 0.40 - 0.5) * 2.0;
		float turb_ring = (e_n2 - 0.5) * 2.0;

		// A 层：外层高速超音速激波环
		float shock_r = mix(0.26, 0.94, pow(exp_t, 0.42));
		float shock_w = mix(0.16, 0.07, exp_t);
		float shock_d = abs(r_norm - shock_r) / max(shock_w, 0.03);
		float shock_fade = 1.0 - smoothstep(0.18, 0.68, exp_t);
		float shock_heat = (1.05 - shock_d + turb_ring * 0.45) * shock_fade;

		// B 层：厚重翻滚的爆裂核心云团（中后段才从中心撕开）
		float core_r = mix(0.36, 0.78, pow(exp_t, 0.45)) + ang_spikes * 0.14 * spike_env;
		float core_d = r_norm / max(core_r, 0.01);
		float cavity = smoothstep(0.32, 0.85, exp_t) * (1.0 - smoothstep(0.0, 0.55, r_norm)) * 0.55;
		float core_cool = smoothstep(0.18, 1.0, exp_t) * 1.12 + smoothstep(0.86, 1.0, exp_t) * 0.45;
		float core_heat = 1.28 - core_d * 0.95 - cavity - core_cool + turb * 0.52;

		heat = max(core_heat, shock_heat) - smoothstep(0.88, 1.0, r_norm) * 1.25;

		// 贴墙/贴地受压热堆积：火焰撞到真实墙面处微提亮，强化“舔墙挤压”物理感
		if (use_occlusion > 0.5) {
			float wall_kiss = step(max_r_norm, 0.95) * (1.0 - smoothstep(0.0, 0.14, max_r_norm - r_norm));
			heat += wall_kiss * 0.28 * (1.0 - smoothstep(0.45, 0.92, exp_t));
		}
	}

	// 7. 硬边缘 Alpha 裁剪（严禁半透明柔边）
	if (heat < alpha_cutoff) {
		discard;
	}

	// 8. 5 色阶硬映射 + 命中白光闪烁
	vec3 final_col;
	if (flash_amount > 0.5) {
		final_col = color_core.rgb;
	} else if (heat >= 0.82) {
		final_col = color_core.rgb;   // #FFF7D6 核心白黄
	} else if (heat >= 0.64) {
		final_col = color_yellow.rgb; // #FFCC33 亮黄
	} else if (heat >= 0.44) {
		final_col = color_orange.rgb; // #FF661A 炽橙
	} else if (heat >= 0.26) {
		final_col = color_red.rgb;    // #B31B1B 暗红
	} else {
		final_col = color_smoke.rgb;  // #2B1B1E 黑烟
	}

	COLOR = vec4(final_col, 1.0);
}
