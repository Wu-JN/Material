shader_type canvas_item;

// Standard Color / Soft layer material for GPU pixel VFX (GPUParticles2D / Sprite2D / AnimatedSprite2D / Line2D).
// translucent = false -> Color layer (4x4 Bayer 1-bit hard cut + optional palette snap)
// translucent = true  -> Soft layer (32-step Bayer translucency for smoke, dust, mist)
#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D palette_tex : filter_nearest, repeat_disable;
uniform int palette_size = 0;
uniform float alpha_scale : hint_range(0.0, 2.0) = 1.0;
uniform bool translucent = false;
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.0;

void fragment() {
	vec4 c = COLOR;
	if (pvfx_apply_pixel(c, FRAGCOORD.xy, alpha_scale, translucent, palette_tex, palette_size)) {
		discard;
	}
	COLOR = vec4(c.rgb * hdr_scale, c.a);
}
