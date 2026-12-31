// World-locked 360-degree valley: generated panorama and restrained lake/mist motion.
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform float yaw_turns = 0.40;
// Pole-preserving latitude warp keeps the vista visible at the downward game camera.
uniform float horizon_drop : hint_range(0.0, 0.7) = 0.42;
uniform float anim_speed = 1.0;
uniform float calm : hint_range(0.0, 1.0) = 0.0;
uniform float board_clearance : hint_range(0.0, 0.5) = 0.22;
uniform float accessibility_contrast : hint_range(0.0, 1.0) = 0.0;
uniform vec3 cloud : source_color = vec3(0.85, 0.89, 0.85);
uniform vec3 mist : source_color = vec3(0.47, 0.57, 0.56);
uniform vec3 ink : source_color = vec3(0.14, 0.17, 0.17);
varying vec3 world_pos;
void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
vec3 sample_panorama(vec2 uv) {
    // Correct derivatives at atan's branch cut before selecting mipmaps.
    vec2 dx = dFdx(uv);
    vec2 dy = dFdy(uv);
    dx.x -= round(dx.x);
    dy.x -= round(dy.x);
    vec3 base = textureGrad(panorama, uv, dx, dy).rgb;
    float u = fract(uv.x);
    // Symmetric edge blending: both sides reach the same boundary average.
    float seam = 1.0 - smoothstep(0.0, 0.035, min(u, 1.0 - u));
    vec3 opposite = textureGrad(panorama, vec2(1.0 - u, uv.y), dx, dy).rgb;
    return mix(base, opposite, seam * 0.5);
}
void fragment() {
    vec3 d = normalize(world_pos - CAMERA_POSITION_WORLD);
    float latitude = (d.y + horizon_drop) / (1.0 + horizon_drop * d.y);
    vec2 uv = vec2(atan(d.x, d.z) / TAU + 0.5 + yaw_turns,
        0.5 - asin(clamp(latitude, -1.0, 1.0)) / PI);
    float t = TIME * anim_speed;
    float horizontal = length(d.xz);
    float lake = smoothstep(0.585, 0.64, uv.y) * (1.0 - smoothstep(0.84, 0.97, uv.y));
    // Periodic world-direction ripples, no azimuth-dependent seams.
    float wave = sin(d.x * 71.0 + d.z * 47.0 + t * 0.32)
        * sin(uv.y * 290.0 - t * 0.42);
    uv.y += wave * 0.00065 * lake * anim_speed;
    vec3 col = sample_panorama(uv);
    // Azimuth-independent polar colours prevent pinching at zenith/nadir.
    vec3 zenith = textureLod(panorama, vec2(0.5, 0.025), 5.0).rgb;
    vec3 nadir = textureLod(panorama, vec2(0.5, 0.975), 5.0).rgb;
    col = mix(zenith, col, smoothstep(0.0, 0.12, uv.y));
    col = mix(col, nadir, smoothstep(0.86, 1.0, uv.y));
    // Low-amplitude mist near the lake horizon; terrain stays fixed.
    float horizon = exp(-pow((uv.y - 0.565) / 0.035, 2.0));
    float drift = sin(d.x * 11.0 + d.z * 8.0 + t * 0.06);
    float haze = horizon * (0.025 + 0.009 * drift * anim_speed) * horizontal;
    col = mix(col, cloud, haze);
    float luminance = dot(col, vec3(0.2126, 0.7152, 0.0722));
    // Restrict downward streaming to the pale, low-saturation waterfall pixels.
    // This affects brightness, never the position of surrounding cliffs.
    float u = fract(uv.x);
    float falls = exp(-pow((u - 0.124) / 0.010, 4.0))
        * smoothstep(0.45, 0.48, uv.y)
        + exp(-pow((u - 0.178) / 0.008, 4.0)) * smoothstep(0.49, 0.52, uv.y)
        + exp(-pow((u - 0.885) / 0.020, 4.0)) * smoothstep(0.41, 0.45, uv.y);
    float colour_range = max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b));
    falls *= (1.0 - smoothstep(0.565, 0.58, uv.y)) * smoothstep(0.48, 0.72, luminance)
        * (1.0 - smoothstep(0.08, 0.18, colour_range));
    col += vec3(0.022 * sin(uv.y * 600.0 - t * 0.7) * falls * anim_speed);
    col = mix(vec3(luminance), col, 0.94);
    col = mix(col * 0.88, mist, 0.025);
    // A gentle focus veil lowers scenic contrast behind the floating board.
    // Only grading is view-dependent; the landscape's coordinates never move.
    vec2 screen_offset = (SCREEN_UV - vec2(0.5)) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
    float clearance = exp(-dot(screen_offset, screen_offset) * 5.0) * board_clearance;
    col = mix(col, mix(cloud, mist, 0.55), clearance);
    // High contrast dims scenery without changing the board lighting.
    col = mix(col, mix(col * 0.48, ink, 0.18), accessibility_contrast);
    col = mix(col, mix(cloud, mist, 0.65), calm);
    ALBEDO = col;
}
