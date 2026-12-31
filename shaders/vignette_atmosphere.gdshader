// Full-screen cinematic atmospheric vignette with biome tinting and low-health crimson pulse.
// Target pipeline: Godot 4.7 Mobile / Forward+ / Compatibility (canvas_item).
// Performance: Pure analytic distance field (0 texture reads, branchless).
shader_type canvas_item;
render_mode unshaded;

group_uniforms BiomeVignette;
uniform vec4 biome_tint : source_color = vec4(0.03, 0.06, 0.12, 1.0);
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.42;
uniform float vignette_radius : hint_range(0.2, 1.2) = 0.76;
uniform float vignette_softness : hint_range(0.1, 1.0) = 0.52;

group_uniforms LowHealthAlert;
uniform float low_health_pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec4 danger_tint : source_color = vec4(0.46, 0.04, 0.08, 1.0);
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Aspect-weighted radial distance from screen center.
	vec2 centered = (UV - vec2(0.5)) * vec2(1.18, 1.0);
	float dist = length(centered) * 1.42;

	float inner = max(0.05, vignette_radius - vignette_softness);
	float vignette_mask = smoothstep(inner, vignette_radius + 0.18, dist);

	// Soft heartbeat wave when low_health_pulse > 0 (held steady when reduced_motion == 1).
	float wave = 0.65 + 0.35 * sin(TIME * 3.8);
	float pulse_factor = mix(wave, 0.65, clamp(reduced_motion, 0.0, 1.0));
	float danger_weight = clamp(low_health_pulse * pulse_factor, 0.0, 1.0);

	// Danger rim reaches slightly further inward than base atmospheric framing.
	float danger_mask = smoothstep(max(0.05, inner - 0.08), vignette_radius + 0.12, dist);

	vec3 final_rgb = mix(biome_tint.rgb, danger_tint.rgb, danger_weight * 0.85);
	float base_alpha = vignette_mask * vignette_strength;
	float danger_alpha = danger_mask * danger_weight * 0.44;
	float final_alpha = clamp(base_alpha + danger_alpha, 0.0, 0.78);

	COLOR = vec4(final_rgb, final_alpha);
}
