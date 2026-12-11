#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rg16f, set = 0, binding = 0) uniform image2D velocity_texture;
layout(r32f, set = 0, binding = 1) uniform readonly image2D curl_texture;
layout(r32f, set = 0, binding = 2) uniform readonly image2D obstacle_texture;

layout(push_constant, std430) uniform SimulationParams
{
    vec4 time_data;
} params;


bool is_fluid(ivec2 pixel)
{
    ivec2 resolution = imageSize(obstacle_texture);

    if (any(lessThan(pixel, ivec2(0))) ||
        any(greaterThanEqual(pixel, resolution)))
        return false;

    return imageLoad(obstacle_texture, pixel).r < 0.5;
}


// Sample curl without crossing solid boundaries.
// 在不跨越固体边界的情况下采样旋度。
float sample_curl(ivec2 pixel, float fallback)
{
    if (!is_fluid(pixel))
        return fallback;

    return imageLoad(curl_texture, pixel).r;
}


void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    ivec2 resolution = imageSize(velocity_texture);

    if (any(greaterThanEqual(pixel, resolution)))
        return;

    // Do not apply vorticity force inside solids.
    // 不在固体内部应用涡度约束力。
    if (!is_fluid(pixel))
    {
        imageStore(velocity_texture, pixel, vec4(0.0));
        return;
    }

    float dt = params.time_data.x;
    float strength = params.time_data.w;

    float curl_center =
        imageLoad(curl_texture, pixel).r;

    // Sample neighboring curl magnitudes.
    // 采样邻居单元格旋度的绝对值。
    float curl_left = abs(sample_curl(
        pixel - ivec2(1, 0), curl_center));

    float curl_right = abs(sample_curl(
        pixel + ivec2(1, 0), curl_center));

    float curl_top = abs(sample_curl(
        pixel - ivec2(0, 1), curl_center));

    float curl_bottom = abs(sample_curl(
        pixel + ivec2(0, 1), curl_center));

    // Calculate the gradient of curl magnitude.
    // 计算旋度绝对值的梯度。
    vec2 gradient = 0.5 * vec2(
        curl_right - curl_left,
        curl_bottom - curl_top
    );

    // Normalize the gradient safely.
    // 安全地归一化梯度。
    vec2 N = gradient /
        max(length(gradient), 0.00001);

    // Calculate the vorticity confinement force.
    // 计算涡度约束力。
    vec2 force = strength * curl_center *
        vec2(N.y, -N.x);

    vec2 velocity =
        imageLoad(velocity_texture, pixel).xy;

    velocity += force * dt;

    // Enforce solid boundary conditions.
    // 应用固体边界条件。
    if (!is_fluid(pixel + ivec2(1, 0)))
        velocity.x = 0.0;

    if (!is_fluid(pixel + ivec2(0, 1)))
        velocity.y = 0.0;

    imageStore(velocity_texture, pixel,
        vec4(velocity, 0.0, 0.0));
}