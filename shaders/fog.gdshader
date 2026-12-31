// Volumetric 2D atmospheric fog shader (Book of Shaders fBM dual-layer drift).
// Target pipeline: Godot 4.7 Mobile / Forward+ / Compatibility (canvas_item).
// Performance: Pure analytic 2-layer 4-octave fBM (0 texture samples, branchless).
shader_type canvas_item;

group_uniforms FogAppearance;
uniform vec4 fog_color : source_color = vec4(0.75, 0.85, 1.0, 0.42);
uniform float density : hint_range(0.0, 2.0) = 1.0;
uniform float softness : hint_range(0.05, 0.95) = 0.45;

group_uniforms FogMotion;
uniform float speed : hint_range(-0.5, 0.5) = 0.015;
uniform float scale : hint_range(0.25, 10.0) = 2.5;

// 2D hash with low-cost trigonometric distribution (The Book of Shaders).
float hash21(vec2 p) {
	vec2 q = fract(p * vec2(123.34, 456.21));
	q += dot(q, q + 45.32);
	return fract(q.x * q.y);
}

// Smooth value noise with cubic Hermite interpolation.
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);

	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 4-octave Fractional Brownian Motion (fixed unrolled loop, no texture lookups).
float fbm(vec2 p) {
	float total = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		total += value_noise(p) * amp;
		p = rot * p * 2.02 + vec2(13.7, 7.3);
		amp *= 0.5;
	}
	return total;
}

void fragment() {
	vec2 scaled_uv = UV * max(scale, 0.25) * 3.0;

	// Dual counter-drifting fBM layers for soft volumetric depth.
	vec2 drift_a = vec2(TIME * speed * 1.4, TIME * speed * 0.22);
	vec2 drift_b = vec2(-TIME * speed * 0.95, TIME * speed * 0.14);

	float layer_a = fbm(scaled_uv + drift_a);
	float layer_b = fbm(scaled_uv * 1.45 + drift_b + vec2(4.2, 1.9));
	float cloud = mix(layer_a, layer_b, 0.48);

	float low_cut = clamp(0.24 - softness * 0.15, 0.05, 0.45);
	float high_cut = clamp(0.68 + softness * 0.22, 0.55, 0.98);
	float noise_mask = smoothstep(low_cut, high_cut, cloud);

	// Smooth vertical and lateral falloff to eliminate rectangular edges completely.
	float top_fade = smoothstep(0.0, 0.34, UV.y);
	float bottom_fade = 1.0 - smoothstep(0.62, 1.0, UV.y);
	float vertical_fade = top_fade * bottom_fade;

	float side_fade = 1.0 - smoothstep(0.18, 0.5, abs(UV.x - 0.5));
	float edge_mask = vertical_fade * side_fade;

	float alpha = clamp(noise_mask * edge_mask * fog_color.a * density, 0.0, 1.0);
	COLOR = vec4(fog_color.rgb, alpha);
}