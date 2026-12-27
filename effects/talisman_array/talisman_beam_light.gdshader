shader_type canvas_item;
render_mode blend_add;

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform float step_fps = 24.0;
uniform vec4 light_color : source_color = vec4(1.0, 0.62, 0.22, 1.0);
uniform float light_strength : hint_range(0.0, 4.0) = 0.72;
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.25;
uniform float beam_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	if (beam_alpha <= 0.01) {
		discard;
	}

	vec2 grid = vec2(26.0, 210.0);
	vec2 suv = pvfx_snap_uv(UV, grid);
	vec2 frag_px = floor(UV * grid);
	float stepped_t = pvfx_step_time(anim_time, step_fps);

	float ax = abs(suv.x - 0.5) * grid.x;
	float y = suv.y;

	// Taper wider toward ground slam tip, slightly narrower high in sky
	float taper = mix(0.68, 1.08, smoothstep(0.0, 0.92, y));
	float sky_fade = smoothstep(0.0, 0.16, y);

	// Stepped vertical downward energy pulses
	float pulse = 0.5 + 0.5 * sin(y * 28.0 - stepped_t * 30.0);
	float n_vert = pvfx_fbm3(vec2(suv.x * 5.2, y * 10.5 - stepped_t * 5.5));

	float core_w = 2.4 * taper + (pulse - 0.5) * 0.7;
	float inner_w = 5.6 * taper + (pulse - 0.5) * 1.6;
	float outer_w = 9.4 * taper + (n_vert - 0.5) * 3.2;

	float intensity = 0.0;
	float sample_t = 0.56;
	if (ax <= core_w) {
		intensity = 1.0;
		sample_t = 0.96;
	} else if (ax <= inner_w) {
		intensity = 0.68;
		sample_t = 0.78;
	} else if (ax <= outer_w) {
		float edge_fade = 1.0 - smoothstep(inner_w, max(outer_w, inner_w + 0.5), ax);
		if (pvfx_dither_discard(edge_fade * 0.85, frag_px)) {
			discard;
		}
		intensity = 0.34;
		sample_t = 0.56;
	} else {
		discard;
	}

	if (pvfx_dither_discard(clamp(beam_alpha * sky_fade, 0.0, 1.0), frag_px)) {
		discard;
	}

	vec3 ramp_col = pvfx_sample_ramp(color_ramp, sample_t, ramp_steps);
	vec3 glow_col = mix(ramp_col, light_color.rgb, 0.32);
	float gain = intensity * max(light_strength * hdr_scale, 0.85);
	COLOR = vec4(glow_col * gain, 1.0);
}
