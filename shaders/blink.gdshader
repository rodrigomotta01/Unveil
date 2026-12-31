// Hit-flash and colored combat telegraph shader for characters and enemies.
// Target pipeline: Godot 4.7 Mobile / Forward+ / Compatibility (canvas_item).
// Preserves full compatibility with `blink_intensity` and adds default `blink_color`.
shader_type canvas_item;

group_uniforms Flash;
uniform vec4 blink_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float blink_intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 tex_color = texture(TEXTURE, UV) * COLOR;
	float amount = clamp(blink_intensity, 0.0, 1.0);
	vec3 flashed_rgb = mix(tex_color.rgb, blink_color.rgb, amount);
	COLOR = vec4(flashed_rgb, tex_color.a);
}
