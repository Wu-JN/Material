shader_type canvas_item;
render_mode blend_add;

#include "res://common/pixel_vfx.gdshaderinc"
#include "flying_sword_shape.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform vec4 light_color : source_color = vec4(1.0);
uniform float light_strength = 0.65;
uniform float glow_intensity = 1.65;
uniform float anim_time = 0.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float charge_flash : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset = 0.0;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.30;

void fragment() {
	vec2 p = fs_pixel_coord(UV);
	int region = fs_sword_region(p);
	if (region == 0) {
		discard;
	}
	if (fs_dissolve_discard(p, dissolve, seed_offset, noise_turbulence, FRAGCOORD.xy)) {
		discard;
	}

	float st = pvfx_step_time(anim_time, 18.0);

	// Spirit pulse traveling guard (-5) -> tip (+14) along the 1px central spine ridge
	float pulse_x = mix(-6.0, 14.0, fract(st * 1.35 + seed_offset * 0.37));
	float pulse = step(abs(p.x - pulse_x), 2.3) * float(region == 5);
	float ridge_hum = 0.08 * float(region == 5);

	// Sharp blinking glint near blade tip
	float tip_wave = sin(st * 11.0 + seed_offset * 6.28318);
	float tip_glint = step(11.6, p.x) * step(abs(p.y), 1.0) * step(0.25, tip_wave) * 0.65;

	// Charge flash boost (keeps outline restrained for crisp readability)
	float flash_boost = charge_flash * ((region == 1) ? 0.12 : 0.50);

	float emit = clamp(pulse * 0.55 + ridge_hum + tip_glint + flash_boost, 0.0, 1.15);
	if (emit <= 0.001) {
		discard;
	}

	float ramp_t = clamp(0.68 + emit * 0.32, 0.0, 1.0);
	vec3 ramp_col = pvfx_sample_ramp(color_ramp, ramp_t, ramp_steps);
	vec3 col = mix(ramp_col, light_color.rgb, 0.35) * emit * 0.42;
	COLOR = vec4(col * light_strength * glow_intensity, 1.0);
}
