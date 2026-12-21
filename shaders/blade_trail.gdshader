shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec3 trail_color : source_color = vec3(1.0, 0.78, 0.35);
uniform vec3 edge_color : source_color = vec3(0.95, 0.22, 0.12);
uniform float intensity : hint_range(0.0, 8.0) = 2.8;

void fragment() {
    float fade_len = smoothstep(0.0, 0.18, UV.x) * (1.0 - UV.x);
    float core = 1.0 - abs(UV.y * 2.0 - 1.0);
    vec3 col = mix(edge_color, trail_color, pow(core, 1.5));
    ALBEDO = col * intensity;
    ALPHA = clamp(fade_len * pow(core, 0.85), 0.0, 1.0);
}
