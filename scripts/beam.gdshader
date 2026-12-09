shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Projector beam from the terminal. Brightest along its core, fading toward the top.

uniform vec4 beam_color : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform float intensity = 0.0;

void fragment() {
	float core = pow(abs(dot(NORMAL, VIEW)), 2.0);
	float flicker = 0.9 + 0.1 * sin(TIME * 23.0 + UV.y * 40.0);
	// CylinderMesh UV.y runs 0 at the top to 1 at the bottom.
	float fade = smoothstep(0.0, 0.8, UV.y);
	ALBEDO = beam_color.rgb * intensity * core * fade * flicker;
}
