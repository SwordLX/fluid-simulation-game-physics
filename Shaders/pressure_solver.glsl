#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(r32f, set = 0, binding = 0) uniform readonly image2D pressure_input;
layout(r32f, set = 0, binding = 1) uniform writeonly image2D pressure_output;
layout(r32f, set = 0, binding = 2) uniform readonly image2D divergence_texture;
layout(r32f, set = 0, binding = 3) uniform readonly image2D obstacle_texture;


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
    ivec2 resolution = imageSize(pressure_output);

    if (any(greaterThanEqual(pixel, resolution)))
        return;

    // Exclude solid cells from pressure solving.
    // 固体单元格不参与压力求解。
    if (!is_fluid(pixel))
    {
        imageStore(pressure_output, pixel, vec4(0.0));
        return;
    }

    float pressure_sum = 0.0;
    float neighbor_count = 0.0;

    const ivec2 offsets[4] = ivec2[4](
        ivec2(-1, 0),
        ivec2(1, 0),
        ivec2(0, -1),
        ivec2(0, 1)
    );

    // Accumulate pressure from valid fluid neighbors.
    // 累加有效流体邻居的压力。
    for (int i = 0; i < 4; i++)
    {
        ivec2 neighbor = pixel + offsets[i];

        if (is_fluid(neighbor))
        {
            pressure_sum += imageLoad(
                pressure_input, neighbor).r;

            neighbor_count += 1.0;
        }
    }

    // Handle isolated fluid cells.
    // 处理没有有效邻居的孤立流体单元格。
    if (neighbor_count == 0.0)
    {
        imageStore(pressure_output, pixel, vec4(0.0));
        return;
    }

    float divergence =
        imageLoad(divergence_texture, pixel).r;

    float old_pressure =
        imageLoad(pressure_input, pixel).r;

    // Calculate Jacobi pressure.
    // 计算 Jacobi 压力。
    float jacobi_pressure =
        (pressure_sum - divergence) / neighbor_count;

    // Apply weighted Jacobi iteration.
    // 应用加权 Jacobi 迭代。
    float new_pressure =
        mix(old_pressure, jacobi_pressure, 2.0 / 3.0);

    imageStore(pressure_output, pixel,
        vec4(new_pressure, 0.0, 0.0, 0.0));
}