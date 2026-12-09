shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// The glass of each pane. Mostly clear, with a fresnel rim and a soft inner edge.
// In slab mode (no frames) the pane's side walls are drawn brighter, so thick glass edges
// outline each pane. Cracked panes fill with light in the scene's color.

#include "res://scripts/hex_pane.gdshaderinc"

uniform vec4 glass_tint : source_color = vec4(0.62, 0.74, 0.92, 1.0);
uniform float glass_alpha = 0.05;
uniform float rim_alpha = 0.22;
uniform float edge_glow = 0.25;
// Slab side walls (UV = (1,1) in the mesh).
uniform float side_brightness = 0.9;
uniform float side_alpha = 0.55;

varying float v_t;
varying float v_crack;
varying float v_path;

void vertex() {
	float t;
	float crack;
	float path;
	pane_vertex(VERTEX, NORMAL, UV2, COLOR, MODEL_MATRIX, t, crack, path);
	v_t = t;
	v_crack = crack;
	v_path = path;
}

void fragment() {
	// r: 0 at the pane center, 1 at the edge; 2 on slab side walls.
	float r = UV.x + UV.y;
	float side = step(1.5, r);
	float edge = smoothstep(0.7, 1.0, min(r, 1.0));
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);

	float reached = smoothstep(v_path - 0.3, v_path, energy_radius);
	vec3 tint = mix(glass_tint.rgb, energy_color.rgb, reached * clamp(energy_level, 0.0, 1.0) * 0.7);
	float band = 1.0 - smoothstep(0.0, 0.8, abs(energy_radius - v_path));

	vec3 col = tint * (0.35 + 0.65 * fres) + tint * edge * edge_glow;
	float alpha = glass_alpha + rim_alpha * fres + edge * 0.05;
	col = mix(col, tint * side_brightness, side);
	alpha = mix(alpha, side_alpha, side);

	col += crack_color(v_crack, COLOR.r) * (0.45 + 0.55 * edge);
	alpha += v_crack * (0.25 + 0.35 * edge);

	col += energy_color.rgb * band * (0.4 + edge);
	alpha += band * 0.15;

	float flash = pane_flash(v_t);
	col += vec3(1.0) * flash;
	alpha = (alpha + flash * 0.25) * pane_fade(v_t);

	col += energy_color.rgb * seal_flash;
	alpha += seal_flash * 0.25;

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
