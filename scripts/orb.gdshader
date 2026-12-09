shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// The orb: its scene's panorama wrapped on a sphere, with a noise dissolve that leaves
// a glowing edge in the scene's color.

uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 glow_color : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform float brightness = 1.0;
uniform float rim_strength = 0.6;
// 0 = solid, 1 = fully dissolved.
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float edge_width = 0.08;
uniform float noise_scale = 3.0;

varying vec3 v_dir;

void vertex() {
	v_dir = normalize(VERTEX);
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	float n = noise(v_dir * noise_scale) * 0.65 + noise(v_dir * noise_scale * 3.1) * 0.35;
	float cut = dissolve * 1.1 - 0.05;
	if (n < cut) {
		discard;
	}
	vec3 col = texture(panorama, UV).rgb * brightness;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	col += glow_color.rgb * rim * rim_strength;
	float edge = (1.0 - smoothstep(0.0, edge_width, n - cut)) * step(0.001, dissolve);
	col = mix(col, glow_color.rgb * 2.0, edge);
	ALBEDO = col;
}
