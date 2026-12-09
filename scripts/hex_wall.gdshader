shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Glass panes of the dome or cylinder (mesh from hex_wall.gd).
// Look: clear centers, a bright beveled frame on every pane, fresnel rim.
// Cracks: as the viewer approaches, panes near them crack like impact glass: lines run from the
//   pane center out toward its corners, plus a ring, growing outward (proximity).
// Shatter: shatter_t 0 -> 1 throws panes outward, starting nearest impact_pos.
// Heal: shatter_t 1 -> 0 plays it backward.
// Energy wave: travels across the floor and then up the glass, pane by pane.

global uniform float energy_radius;
global uniform vec4 energy_color;
global uniform float energy_level;

uniform float wall_radius = 5.5;
uniform float dome = 1.0;
uniform vec4 glass_tint : source_color = vec4(0.62, 0.74, 0.92, 1.0);
uniform float glass_alpha = 0.05;
uniform float rim_alpha = 0.22;
// Pane frame: width as a fraction of the pane radius, brightness and opacity.
uniform float frame_width = 0.07;
uniform float frame_strength = 0.9;
uniform float frame_alpha = 0.45;
uniform float bevel_strength = 0.25;
uniform float crack_width = 0.018;
uniform float proximity = 0.0;
uniform vec3 head_pos = vec3(0.0);
// Meters around the viewer where cracks grow.
uniform float crack_reach = 3.0;
// Fraction of panes slightly cracked as soon as a scene is loaded: a hint that the wall can break.
uniform float base_cracks = 0.05;
uniform float crack_enable = 1.0;
uniform float shatter_t = 0.0;
uniform vec3 impact_pos = vec3(0.0, 1.5, 5.5);
// Part of the animation spent sweeping across the glass.
uniform float sweep = 0.5;
uniform float fly_distance = 7.0;
uniform float seal_flash = 0.0;

varying float v_t;
varying float v_crack;
varying float v_path;

vec3 rotate_axis(vec3 v, vec3 k, float a) {
	return v * cos(a) + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - cos(a));
}

float hash1(float x) {
	return fract(sin(x * 91.7 + 13.1) * 43758.5453);
}

void vertex() {
	float rnd = COLOR.r;
	float rnd2 = COLOR.g;
	vec3 dir;
	vec3 center;
	if (dome > 0.5) {
		float el = UV2.y;
		dir = vec3(cos(el) * cos(UV2.x), sin(el), cos(el) * sin(UV2.x));
		center = dir * wall_radius;
		center.y = max(center.y, 0.0);
		v_path = wall_radius * (1.0 + max(el, 0.0));
	} else {
		dir = vec3(cos(UV2.x), 0.0, sin(UV2.x));
		center = dir * wall_radius + vec3(0.0, UV2.y, 0.0);
		v_path = wall_radius + UV2.y;
	}

	// Cracks: which panes crack is fixed per pane (rnd2); how far depends on proximity.
	vec3 world_center = (MODEL_MATRIX * vec4(center, 1.0)).xyz;
	float near = 1.0 - smoothstep(0.0, crack_reach, distance(world_center, head_pos));
	float crackness = crack_enable * (base_cracks + proximity * (0.1 + 0.9 * near));
	v_crack = clamp((crackness - rnd2) * 4.0, 0.0, 1.0);

	// Shatter: each pane waits its turn based on distance from the impact.
	float dist = distance(center, impact_pos) / (2.0 * wall_radius);
	float delay = clamp(dist, 0.0, 1.0) * sweep + rnd * 0.08;
	float span = 1.0 - sweep - 0.08;
	float t = clamp((shatter_t - delay) / span, 0.0, 1.0);
	float e = t * t;
	vec3 off = VERTEX - center;
	vec3 tangent = cross(vec3(0.0, 1.0, 0.0), dir);
	tangent = length(tangent) < 0.01 ? vec3(1.0, 0.0, 0.0) : normalize(tangent);
	vec3 axis = normalize(mix(tangent, cross(dir, tangent), rnd2));
	off = rotate_axis(off, axis, t * (2.0 + 6.0 * rnd)) * (1.0 - 0.5 * t);
	VERTEX = center + off
		+ dir * (fly_distance * e + 0.4 * t)
		+ vec3(0.0, -2.5 * e + 0.8 * t * rnd2, 0.0);
	v_t = t;
}

void fragment() {
	// r: 0 at the pane center, 1 on its rim (see hex_wall.gd).
	float r = UV.x + UV.y;
	float frame = smoothstep(1.0 - frame_width, 1.0 - frame_width * 0.4, r);
	float bevel = smoothstep(1.0 - frame_width * 3.5, 1.0 - frame_width, r) * (1.0 - frame);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);

	// Once the energy wave reaches a pane, the glass takes the scene's color.
	float reached = smoothstep(v_path - 0.3, v_path, energy_radius);
	vec3 tint = mix(glass_tint.rgb, energy_color.rgb, reached * clamp(energy_level, 0.0, 1.0) * 0.7);
	float band = 1.0 - smoothstep(0.0, 0.8, abs(energy_radius - v_path));

	vec3 col = tint * (0.35 + 0.65 * fres);
	float alpha = glass_alpha + rim_alpha * fres;
	col += tint * (frame * frame_strength + bevel * bevel_strength);
	alpha += frame * frame_alpha + bevel * 0.06;

	// Impact cracks: spokes from the center toward the corners, and one ring.
	float wedge = floor(COLOR.b * 6.0 + 0.5);
	float reach = v_crack * 1.2;
	float spoke_a = (1.0 - smoothstep(crack_width * 0.4, crack_width, UV.y)) * step(hash1(COLOR.r * 37.0 + wedge), v_crack * 0.9);
	float spoke_b = (1.0 - smoothstep(crack_width * 0.4, crack_width, UV.x)) * step(hash1(COLOR.r * 37.0 + mod(wedge + 1.0, 6.0)), v_crack * 0.9);
	float ring_r = 0.35 + 0.35 * fract(COLOR.r * 7.7);
	float ring = (1.0 - smoothstep(crack_width * 0.4, crack_width, abs(r - ring_r))) * step(0.55, v_crack);
	float crack = max(max(spoke_a, spoke_b) * step(r, reach), ring) * (1.0 - frame);
	vec3 crack_col = energy_color.rgb * (1.0 + 0.8 * proximity) + vec3(0.3) * proximity * proximity;
	col += crack_col * crack + energy_color.rgb * frame * v_crack * 0.8;
	alpha += crack * 0.7;

	col += energy_color.rgb * band * (0.5 + frame);
	alpha += band * 0.2;

	// Each pane flashes as it breaks free, then fades out as it flies.
	float flash = (1.0 - smoothstep(0.0, 0.25, v_t)) * step(0.001, v_t);
	col += vec3(1.0) * flash * 1.2 + energy_color.rgb * v_t * frame;
	alpha = (alpha + flash * 0.3) * (1.0 - smoothstep(0.6, 1.0, v_t));

	col += energy_color.rgb * seal_flash * (0.5 + frame * 2.0);
	alpha += seal_flash * 0.3;

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
