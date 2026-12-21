shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

uniform vec3 shallow_color : source_color = vec3(0.16, 0.17, 0.13);
uniform vec3 deep_color : source_color = vec3(0.04, 0.05, 0.045);
uniform vec3 rot_shallow_color : source_color = vec3(0.24, 0.07, 0.06);
uniform vec3 rot_deep_color : source_color = vec3(0.08, 0.02, 0.025);
uniform float rot_tint : hint_range(0.0, 1.0) = 0.0;

uniform float roughness_val : hint_range(0.01, 0.3) = 0.035;
uniform float metallic_val : hint_range(0.0, 0.5) = 0.08;
uniform float refraction_strength : hint_range(0.0, 0.05) = 0.016;
uniform float beer_factor : hint_range(0.5, 10.0) = 4.2;
uniform float wave_speed = 0.35;
uniform float wave_scale = 0.55;

// 16 interactive ripple slots: (world_x, world_z, start_time, strength)
uniform vec4 ripples[16];
uniform float current_time = 0.0;

varying vec3 world_pos;

float hash21(vec2 p) {
    p = fract(p * vec2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

float noise2d(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; i++) {
        v += amp * noise2d(p);
        p = p * 2.07 + vec2(17.1, 31.7);
        amp *= 0.5;
    }
    return v;
}

float eval_height(vec2 xz) {
    float t = current_time * wave_speed;
    float w1 = fbm(xz * wave_scale + vec2(t * 0.45, t * 0.28));
    float w2 = fbm(xz * wave_scale * 1.8 - vec2(t * 0.32, -t * 0.41));
    float h = (w1 * 0.6 + w2 * 0.4) * 0.025;

    // Interactive circular ripples from footsteps, rolls, attacks
    for (int i = 0; i < 16; i++) {
        vec4 r = ripples[i];
        if (r.w <= 0.001) {
            continue;
        }
        float age = current_time - r.z;
        if (age < 0.0 || age > 3.2) {
            continue;
        }
        float dist = length(xz - r.xy);
        float radius = age * 3.8;
        float band = exp(-pow((dist - radius) * 2.3, 2.0));
        float decay = exp(-age * 1.45) * r.w;
        float ring = sin((dist - radius) * 14.0) * band * decay;
        h += ring * 0.055;
    }
    return h;
}

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    // Finite difference normal from procedural waves + dynamic ripples
    float eps = 0.06;
    float h0 = eval_height(world_pos.xz);
    float hx = eval_height(world_pos.xz + vec2(eps, 0.0));
    float hz = eval_height(world_pos.xz + vec2(0.0, eps));
    vec3 w_norm = normalize(vec3(h0 - hx, eps * 0.85, h0 - hz));

    // Convert world normal to view space for Godot's NORMAL
    vec3 view_norm = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);
    NORMAL = view_norm;

    // Depth-based shallow water clarity & refraction (Godot 4.3+ reverse-Z safe)
    float depth_raw = texture(depth_texture, SCREEN_UV).r;
    vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
    vec4 view_scene = INV_PROJECTION_MATRIX * ndc;
    view_scene.xyz /= view_scene.w;
    float scene_depth = -view_scene.z;
    float water_depth = max(0.0, scene_depth - (-VERTEX.z));

    // Refracted underwater floor color
    vec2 refract_uv = clamp(SCREEN_UV + w_norm.xz * refraction_strength, vec2(0.002), vec2(0.998));
    vec3 underwater = texture(screen_texture, refract_uv).rgb;

    vec3 col_shallow = mix(shallow_color, rot_shallow_color, rot_tint);
    vec3 col_deep = mix(deep_color, rot_deep_color, rot_tint);
    float depth_blend = 1.0 - exp(-water_depth * beer_factor);
    vec3 water_tint = mix(col_shallow, col_deep, clamp(depth_blend, 0.0, 1.0));

    // Fresnel for crisp grazing reflections
    float ndotv = clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0);
    float fresnel = pow(1.0 - ndotv, 4.0);

    // Subtle foam crest on strong ripples
    float ripple_foam = smoothstep(0.028, 0.055, abs(h0 - 0.012)) * 0.25;
    vec3 foam_col = mix(vec3(0.86, 0.84, 0.76), vec3(0.85, 0.35, 0.32), rot_tint * 0.7);

    vec3 base_col = mix(underwater * 0.78, water_tint, clamp(0.32 + depth_blend * 0.55, 0.0, 0.92));
    base_col = mix(base_col, foam_col, ripple_foam);

    ALBEDO = base_col;
    ROUGHNESS = mix(roughness_val, 0.16, ripple_foam);
    METALLIC = mix(metallic_val, 0.35, fresnel);
    SPECULAR = 0.85;
    ALPHA = clamp(0.82 + fresnel * 0.18, 0.0, 0.98);
}
