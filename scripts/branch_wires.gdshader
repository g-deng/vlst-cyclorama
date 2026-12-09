shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Branching floor wires (mesh from branch_wires.gd). Dark metal when idle; the energy wave lights
// them by distance along the wire, and pulses of current keep flowing outward once lit.

global uniform float energy_radius;
global uniform vec4 energy_color;
global uniform float energy_level;

uniform vec4 metal_color : source_color = vec4(0.09, 0.1, 0.12, 1.0);
uniform float idle_glow = 0.15;
uniform float front_width = 0.4;
uniform float pulse_speed = 1.6;
uniform float pulse_spacing = 1.3;
uniform float pulse_strength = 0.8;

void fragment() {
	float s = UV.x;
	float core = 1.0 - smoothstep(0.2, 1.0, abs(UV.y));
	float lit = 1.0 - smoothstep(energy_radius - 0.1, energy_radius, s);
	float front = exp(-pow((s - energy_radius) / front_width, 2.0)) * step(0.05, energy_radius);
	float pulse = smoothstep(0.85, 1.0, fract((s - TIME * pulse_speed) / pulse_spacing));
	float level = idle_glow + lit * energy_level * (1.3 + pulse * pulse_strength) + front * 2.5;
	vec3 metal = metal_color.rgb * (0.6 + 0.4 * core);
	ALBEDO = metal + energy_color.rgb * level * core;
}
