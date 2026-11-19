shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D pano : source_color, filter_linear, repeat_disable;
uniform vec3 center = vec3(0.0, 1.6, 0.0); // station point in Godot coords

varying vec3 world_pos;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec3 d = normalize(world_pos - center);
    float u = atan(-d.x, d.z) / TAU + 0.5;
    float v = acos(clamp(d.y, -1.0, 1.0)) / PI;
    ALBEDO = texture(pano, vec2(u, v)).rgb;
}