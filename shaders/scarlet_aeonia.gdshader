shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 core_color : source_color = vec3(1.0, 0.28, 0.12);
uniform vec3 petal_color : source_color = vec3(0.62, 0.04, 0.06);
uniform float emission_strength : hint_range(0.0, 10.0) = 3.2;
uniform float bloom_progress : hint_range(0.0, 1.0) = 1.0;

void vertex() {
    float sway = sin(TIME * 3.5 + VERTEX.x * 2.5 + VERTEX.z * 2.5) * 0.08 * VERTEX.y;
    VERTEX.x += sway;
    VERTEX.z += sway * 0.7;
}

void fragment() {
    float ndotv = clamp(dot(normalize(VIEW), normalize(NORMAL)), 0.0, 1.0);
    float fresnel = pow(1.0 - ndotv, 2.2);
    float pulse = 0.85 + 0.25 * sin(TIME * 5.0 + UV.y * 8.0);
    float vein = smoothstep(0.45, 0.95, abs(sin(UV.x * 24.0 + UV.y * 6.0)));

    vec3 col = mix(petal_color, core_color, fresnel * 0.75 + vein * 0.25);
    ALBEDO = col;
    ROUGHNESS = 0.35;
    EMISSION = col * emission_strength * (0.55 + fresnel * 1.1) * pulse * bloom_progress;
    ALPHA = clamp((0.55 + fresnel * 0.45) * bloom_progress, 0.0, 0.95);
}
