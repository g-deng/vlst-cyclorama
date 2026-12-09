shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Emissive parts: pedestal and terminal glow, and any material named glow_* in your models.
// use_room_energy = 1 follows the room's energy wave (color and level) instead of glow_color.

global uniform vec4 energy_color;
global uniform float energy_level;

uniform vec4 glow_color : source_color = vec4(0.5, 0.8, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float use_room_energy : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed = 1.2;
uniform float pulse_amount = 0.12;

void fragment() {
	vec3 c = mix(glow_color.rgb, energy_color.rgb, use_room_energy);
	float level = mix(intensity, 0.3 + energy_level * 1.4, use_room_energy);
	float pulse = 1.0 + pulse_amount * sin(TIME * pulse_speed);
	ALBEDO = c * level * pulse;
}
