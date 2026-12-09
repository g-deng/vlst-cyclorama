shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// The solid frame around each pane: lit metal with a faint glow of its own, so it reads in dark
// scenes. Cracked panes' frames blaze in the scene's color. Flying frames burn away with a
// glowing edge rather than popping out.

#include "res://scripts/hex_pane.gdshaderinc"

uniform vec4 frame_color : source_color = vec4(0.72, 0.77, 0.85, 1.0);
uniform float frame_metallic = 0.7;
uniform float frame_roughness = 0.3;
uniform float frame_glow = 0.15;

varying float v_t;
varying float v_crack;
varying float v_path;
varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
	float t;
	float crack;
	float path;
	pane_vertex(VERTEX, NORMAL, UV2, COLOR, MODEL_MATRIX, t, crack, path);
	v_t = t;
	v_crack = crack;
	v_path = path;
}

void fragment() {
	float fade = pane_fade(v_t);
	float n = pane_noise(v_local * 14.0);
	if (v_t > 0.0 && n > fade) {
		discard;
	}
	float burn = (1.0 - smoothstep(0.0, 0.12, fade - n)) * step(0.001, v_t);
	float reached = smoothstep(v_path - 0.3, v_path, energy_radius) * clamp(energy_level, 0.0, 1.0);
	float band = 1.0 - smoothstep(0.0, 0.8, abs(energy_radius - v_path));
	vec3 em = frame_color.rgb * frame_glow + energy_color.rgb * reached * 0.25;
	em += energy_color.rgb * band * 1.5;
	em += crack_color(v_crack, COLOR.r) * 1.3;
	em += vec3(1.5) * pane_flash(v_t);
	em += energy_color.rgb * burn * 3.0;
	em += energy_color.rgb * seal_flash * 2.0;

	ALBEDO = frame_color.rgb;
	METALLIC = frame_metallic;
	ROUGHNESS = frame_roughness;
	EMISSION = em;
}
