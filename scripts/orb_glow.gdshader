shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 glow_color : source_color = vec4(0.5, 0.8, 1.0, 1.0);
uniform float intensity = 1.5;
uniform float rim_power = 2.5;
uniform float pulse_speed = 1.5;
uniform float pulse_amount = 0.25;

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	float pulse = 1.0 + pulse_amount * sin(TIME * pulse_speed);
	ALBEDO = glow_color.rgb * intensity * pulse;
	ALPHA = clamp(rim, 0.0, 1.0);
}
