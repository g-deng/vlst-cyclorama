// Shared by hex_glass.gdshader and hex_frame.gdshader: where each pane is, when it breaks,
// how it flies, how cracked it is, and when the energy wave reaches it.
// Mesh layout is described in hex_wall.gd.

global uniform float energy_radius;
global uniform vec4 energy_color;
global uniform float energy_level;

uniform float wall_radius = 5.5;
uniform float dome = 1.0;
uniform float proximity = 0.0;
uniform vec3 head_pos = vec3(0.0);
// Meters around the viewer where panes light up as they crack.
uniform float crack_reach = 3.0;
// Fraction of panes faintly lit as soon as a scene is loaded: a hint that the wall can break.
uniform float base_cracks = 0.05;
uniform float crack_enable = 1.0;
// Crack brightness: base, extra at full proximity.
uniform float crack_brilliance = 2.0;
uniform float crack_boost = 3.0;
uniform float shatter_t = 0.0;
uniform vec3 impact_pos = vec3(0.0, 1.5, 5.5);
// Part of the animation spent sweeping across the glass.
uniform float sweep = 0.5;
uniform float fly_distance = 7.0;
uniform float seal_flash = 0.0;

vec3 rotate_axis(vec3 v, vec3 k, float a) {
	return v * cos(a) + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - cos(a));
}

// Moves one vertex of a pane. Outputs: t = this pane's shatter progress (0..1),
// crack = how lit-up the pane is (0..1), path = wave distance at which the pane lights.
void pane_vertex(inout vec3 v, inout vec3 n, vec2 info, vec4 col, mat4 model,
		out float t, out float crack, out float path) {
	float rnd = col.r;
	float rnd2 = col.g;
	vec3 dir;
	vec3 center;
	if (dome > 0.5) {
		dir = vec3(cos(info.y) * cos(info.x), sin(info.y), cos(info.y) * sin(info.x));
		center = dir * wall_radius;
		center.y = max(center.y, 0.0);
		path = wall_radius * (1.0 + max(info.y, 0.0));
	} else {
		dir = vec3(cos(info.x), 0.0, sin(info.x));
		center = dir * wall_radius + vec3(0.0, info.y, 0.0);
		path = wall_radius + info.y;
	}

	vec3 world_center = (model * vec4(center, 1.0)).xyz;
	float near = 1.0 - smoothstep(0.0, crack_reach, distance(world_center, head_pos));
	float crackness = crack_enable * (base_cracks + proximity * (0.1 + 0.9 * near));
	crack = clamp((crackness - rnd2) * 4.0, 0.0, 1.0);

	float dist = distance(center, impact_pos) / (2.0 * wall_radius);
	float delay = clamp(dist, 0.0, 1.0) * sweep + rnd * 0.08;
	float span = 1.0 - sweep - 0.08;
	t = clamp((shatter_t - delay) / span, 0.0, 1.0);
	float e = t * t;
	vec3 tangent = cross(vec3(0.0, 1.0, 0.0), dir);
	tangent = length(tangent) < 0.01 ? vec3(1.0, 0.0, 0.0) : normalize(tangent);
	vec3 axis = normalize(mix(tangent, cross(dir, tangent), rnd2));
	float angle = t * (2.0 + 6.0 * rnd);
	vec3 off = rotate_axis(v - center, axis, angle) * (1.0 - 0.6 * t);
	n = rotate_axis(n, axis, angle);
	v = center + off
		+ dir * (fly_distance * e + 0.4 * t)
		+ vec3(0.0, -2.5 * e + 0.8 * t * rnd2, 0.0);
}

// How visible a flying shard still is: 1 while intact, fading to 0 as it flies off.
float pane_fade(float t) {
	return 1.0 - smoothstep(0.25, 0.95, t);
}

// Soft white flash as a pane breaks free.
float pane_flash(float t) {
	return smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.06, 0.4, t));
}

float pane_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float pane_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(pane_hash(i), pane_hash(i + vec3(1, 0, 0)), f.x),
			mix(pane_hash(i + vec3(0, 1, 0)), pane_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(pane_hash(i + vec3(0, 0, 1)), pane_hash(i + vec3(1, 0, 1)), f.x),
			mix(pane_hash(i + vec3(0, 1, 1)), pane_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Color a cracked pane glows with. Panes about to break flicker.
vec3 crack_color(float crack, float rnd) {
	float flicker = 1.0 - 0.25 * smoothstep(0.7, 1.0, proximity) * (0.5 + 0.5 * sin(TIME * 23.0 + rnd * 60.0));
	return (energy_color.rgb * (crack_brilliance + crack_boost * proximity)
		+ vec3(0.6) * proximity * proximity) * crack * flicker;
}
