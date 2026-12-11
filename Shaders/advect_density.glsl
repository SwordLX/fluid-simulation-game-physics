#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform readonly image2D density_input;
layout(rgba16f, set = 0, binding = 1) uniform writeonly image2D density_output;
layout(rg16f, set = 0, binding = 2) uniform readonly image2D velocity_texture;
layout(r32f, set = 0, binding = 3) uniform readonly image2D obstacle_texture;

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


// Trace backward without crossing solid cells.
// 进行反向追踪，禁止穿过固体单元格。
vec2 trace_back(ivec2 pixel, vec2 target)
{
    ivec2 resolution = imageSize(obstacle_texture);

    vec2 origin = vec2(pixel);

    target = clamp(target, vec2(0.0),
        vec2(resolution - ivec2(1)));

    vec2 direction = target - origin;

    if (length(direction) < 0.00001)
        return origin;

    ivec2 cell = pixel;
    ivec2 step_direction = ivec2(sign(direction));

    vec2 t_delta =
        1.0 / max(abs(direction), vec2(0.00000001));

    vec2 t_next = 0.5 * t_delta;

    // Traverse cells along the backtracing segment.
    // 遍历反向追踪路径经过的单元格。
    for (int i = 0; i < resolution.x + resolution.y; i++)
    {
        float t = min(t_next.x, t_next.y);

        if (t > 1.0)
            return target;

        // Handle grid corner intersections.
        // 处理网格角点相交的情况。
        if (t_next.x == t_next.y)
        {
            ivec2 next_x = cell + ivec2(step_direction.x, 0);
            ivec2 next_y = cell + ivec2(0, step_direction.y);

            if (!is_fluid(next_x) || !is_fluid(next_y) ||
                !is_fluid(cell + step_direction))
            {
                return origin + direction *
                    max(0.0, t - 0.001 / length(direction));
            }

            cell += step_direction;
            t_next += t_delta;
        }
        else
        {
            if (t_next.x < t_next.y)
            {
                cell.x += step_direction.x;
                t_next.x += t_delta.x;
            }
            else
            {
                cell.y += step_direction.y;
                t_next.y += t_delta.y;
            }

            // Stop before entering a solid cell.
            // 在进入固体单元格之前停止。
            if (!is_fluid(cell))
            {
                return origin + direction *
                    max(0.0, t - 0.001 / length(direction));
            }
        }
    }

    return target;
}


// Interpolate density using valid fluid samples.
// 仅使用有效的流体样本进行密度插值。
vec4 sample_density(vec2 position, ivec2 fallback)
{
    ivec2 base = ivec2(floor(position));
    vec2 f = fract(position);

    ivec2 anchor = ivec2(floor(position + vec2(0.5)));

    const ivec2 offsets[4] = ivec2[4](
        ivec2(0, 0),
        ivec2(1, 0),
        ivec2(0, 1),
        ivec2(1, 1)
    );

    float weights[4] = float[4](
        (1.0 - f.x) * (1.0 - f.y),
        f.x * (1.0 - f.y),
        (1.0 - f.x) * f.y,
        f.x * f.y
    );

    vec4 result = vec4(0.0);
    float total_weight = 0.0;

    for (int i = 0; i < 4; i++)
    {
        ivec2 sample_pixel = base + offsets[i];

        // Reject solid samples.
        // 排除固体样本。
        if (!is_fluid(sample_pixel))
            continue;

        // Reject diagonal samples across blocked corners.
        // 排除跨越封闭角落的对角线样本。
        ivec2 d = sample_pixel - anchor;

        if (d.x != 0 && d.y != 0 &&
            !is_fluid(anchor + ivec2(d.x, 0)) &&
            !is_fluid(anchor + ivec2(0, d.y)))
            continue;

        result += imageLoad(
            density_input, sample_pixel) * weights[i];

        total_weight += weights[i];
    }

    // Normalize the remaining interpolation weights.
    // 对剩余的插值权重进行归一化。
    if (total_weight > 0.00001)
        return result / total_weight;

    return imageLoad(density_input, fallback);
}


void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    ivec2 resolution = imageSize(density_output);

    if (any(greaterThanEqual(pixel, resolution)))
        return;

    // Keep solid cells empty.
    // 保证固体内部不存在密度。
    if (!is_fluid(pixel))
    {
        imageStore(density_output, pixel,
            vec4(0.0, 0.0, 0.0, 1.0));
        return;
    }

    float dt = params.time_data.x;
    float dissipation = params.time_data.y;

    // Reconstruct cell-centered velocity.
    // 重建单元格中心的速度。
    vec2 velocity =
        imageLoad(velocity_texture, pixel).xy;

    float u_left = 0.0;
    float v_top = 0.0;

    if (is_fluid(pixel - ivec2(1, 0)))
        u_left = imageLoad(
            velocity_texture, pixel - ivec2(1, 0)).x;

    if (is_fluid(pixel - ivec2(0, 1)))
        v_top = imageLoad(
            velocity_texture, pixel - ivec2(0, 1)).y;

    if (!is_fluid(pixel + ivec2(1, 0)))
        velocity.x = 0.0;

    if (!is_fluid(pixel + ivec2(0, 1)))
        velocity.y = 0.0;

    velocity = 0.5 * (velocity + vec2(u_left, v_top));

    // Perform obstacle-aware backtracing.
    // 执行考虑障碍物的反向追踪。
    vec2 previous_position = trace_back(
        pixel, vec2(pixel) - velocity * dt
    );

    vec4 density = sample_density(
        previous_position, pixel
    );

    // Apply density dissipation.
    // 应用密度耗散。
    density.rgb *= exp(-dissipation * dt);
    density.a = 1.0;

    imageStore(density_output, pixel, density);
}