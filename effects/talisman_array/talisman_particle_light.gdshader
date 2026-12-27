shader_type canvas_item;
render_mode blend_add;

#include "res://common/pixel_vfx.gdshaderinc"

uniform float light_strength : hint_range(0.0, 4.0) = 0.62;
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.25;

void fragment() {
	float luma = max(COLOR.r, max(COLOR.g, COLOR.b));
	if (COLOR.a < 0.08 || luma < 0.10 || pvfx_dither_discard(clamp(COLOR.a, 0.0, 1.0), floor(FRAGCOORD.xy))) {
		discard;
	}
	vec3 out_rgb = COLOR.rgb * max(light_strength * hdr_scale, 0.72);
	COLOR = vec4(out_rgb, 1.0);
}
