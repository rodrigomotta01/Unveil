// Unshaded parallax foreground shader with subtle atmospheric depth tinting.
// Target pipeline: Godot 4.7 Mobile / Forward+ / Compatibility (canvas_item).
// Keeps foreground silhouettes clean and readable without interfering with gameplay lighting.
shader_type canvas_item;
render_mode unshaded;

group_uniforms DepthAtmosphere;
uniform vec4 depth_tint : source_color = vec4(0.05, 0.07, 0.13, 1.0);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.18;
uniform float bottom_shadow : hint_range(0.0, 1.0) = 0.22;

void fragment() {
	vec4 tex_color = texture(TEXTURE, UV) * COLOR;
	float vertical_grad = smoothstep(0.35, 1.0, UV.y);
	float atmospheric_mix = clamp(tint_strength + vertical_grad * bottom_shadow, 0.0, 0.65);
	vec3 shaded_rgb = mix(tex_color.rgb, depth_tint.rgb, atmospheric_mix);
	COLOR = vec4(shaded_rgb, tex_color.a);
}