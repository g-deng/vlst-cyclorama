shader_type spatial;
// Room floor: dark polished surface. Optional hex grid of wires and six radial trunks
// (grid_strength; off by default now that branch_wires draws the wiring). The floor itself
// brightens slightly as the energy wave passes.
// The wires glow in the energy color inside energy_radius, with a bright leading edge as the
// wave travels. The dais rim pulses (room_beacon) while the wall is broken.
// Works in world space, so it can go on any floor mesh with no UVs.

global uniform float energy_radius;
global uniform vec4 energy_color;
global uniform float energy_level;
global uniform float room_beacon;
global uniform vec3 room_center;

uniform vec4 base_color : source_color = vec4(0.045, 0.05, 0.065, 1.0);
uniform float base_roughness = 0.45;
uniform float base_metallic = 0.6;
// Hex size in meters.
uniform float cell = 0.55;
uniform float line_width = 0.03;
uniform float idle_glow = 0.12;
uniform float grid_strength = 0.0;
uniform float wave_sheen = 0.12;
uniform float front_width = 0.35;
uniform float dais_radius = 1.5;
uniform float room_radius = 5.5;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Returns (distance to nearest hex edge, cell id).
vec3 hex_coords(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(g);
	float hd = max(dot(q, normalize(r)), q.x);
	return vec3(0.5 - hd, p - g);
}

void fragment() {
	vec2 p = v_world.xz - room_center.xz;
	float d = length(p);

	vec3 hc = hex_coords(p / cell);
	float line = 1.0 - smoothstep(line_width * 0.5, line_width, hc.x * cell);
	float id_r = fract(sin(dot(hc.yz, vec2(12.9898, 78.233))) * 43758.5453);

	// Six radial trunks from the terminal out to the wall.
	float ang = atan(p.y, p.x);
	float spoke_d = abs(sin(ang * 3.0)) * d;
	float spoke = (1.0 - smoothstep(line_width * 0.6, line_width * 1.6, spoke_d)) * step(0.5, d);

	float wires = max(line * (0.3 + 0.7 * id_r), spoke * 1.3);
	float lit = 1.0 - smoothstep(energy_radius - 0.05, energy_radius, d);
	float front = exp(-pow((d - energy_radius) / front_width, 2.0)) * step(0.05, energy_radius);
	float level = idle_glow + lit * energy_level + front * 1.6;

	float rim = 1.0 - smoothstep(0.015, 0.05, abs(d - dais_radius));
	float beacon = room_beacon * (0.5 + 0.5 * sin(TIME * 3.0));
	float rim_level = 0.35 + energy_level * 0.6 + beacon * 2.0 + front;

	vec3 em = energy_color.rgb * (wires * level * grid_strength + rim * rim_level + front * wave_sheen);
	em *= 1.0 - smoothstep(room_radius - 0.25, room_radius, d);

	ALBEDO = base_color.rgb;
	ROUGHNESS = base_roughness;
	METALLIC = base_metallic;
	EMISSION = em;
}
