#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rg16f, set = 0, binding = 0) uniform readonly image2D velocity_texture;
layout(r32f, set = 0, binding = 1) uniform writeonly image2D curl_texture;
layout(r32f, set = 0, binding = 2) uniform readonly image2D obstacle_texture;


bool is_fluid(ivec2 pixel)
{
    ivec2 resolution = imageSize(obstacle_texture);

    if (any(lessThan(pixel, ivec2(0))) ||
        any(greaterThanEqual(pixel, resolution)))
        return false;

    return imageLoad(obstacle_texture, pixel).r < 0.5;
}


void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    ivec2 resolution = imageSize(curl_texture);

    if (any(greaterThanEqual(pixel, resolution)))
        return;

    // Solid cells do not participate in curl calculation.
    // 固体单元格不参与旋度计算。
    if (!is_fluid(pixel))
    {
        imageStore(curl_texture, pixel, vec4(0.0));
        return;
    }

    vec2 velocity_center =
        imageLoad(velocity_texture, pixel).xy;

    // Approximate neighboring tangential velocity at walls.
    // 近似处理墙壁处相邻单元格的切向速度。
    vec2 velocity_right = velocity_center;
    vec2 velocity_bottom = velocity_center;

    // Sample valid fluid neighbors only.
    // 仅采样有效的流体邻居。
    if (is_fluid(pixel + ivec2(1, 0)))
        velocity_right = imageLoad(
            velocity_texture, pixel + ivec2(1, 0)).xy;

    if (is_fluid(pixel + ivec2(0, 1)))
        velocity_bottom = imageLoad(
            velocity_texture, pixel + ivec2(0, 1)).xy;

    // Calculate the curl of the velocity field.
    // 计算速度场的旋度。
    float curl =
        (velocity_right.y - velocity_center.y) -
        (velocity_bottom.x - velocity_center.x);

    imageStore(curl_texture, pixel,
        vec4(curl, 0.0, 0.0, 0.0));
}