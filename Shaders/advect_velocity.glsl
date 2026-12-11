#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rg16f, set = 0, binding = 0) uniform readonly image2D velocity_input;
layout(rg16f, set = 0, binding = 1) uniform writeonly image2D velocity_output;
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


// Remove velocity components blocked by solids.
// 移除被固体阻挡的速度分量。
vec2 apply_boundary(vec2 velocity, ivec2 pixel)
{
    if (!is_fluid(pixel))
        return vec2(0.0);

    if (!is_fluid(pixel + ivec2(1, 0)))
        velocity.x = 0.0;

    if (!is_fluid(pixel + ivec2(0, 1)))
        velocity.y = 0.0;

    return velocity;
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

            if (!is_fluid(cell))
            {
                return origin + direction *
                    max(0.0, t - 0.001 / length(direction));
            }
        }
    }

    return target;
}


// Sample velocity from valid fluid cells.
// 从有效的流体单元格中采样速度。
vec2 sample_velocity(vec2 position, ivec2 fallback)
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

    vec2 result = vec2(0.0);
    float total_weight = 0.0;

    for (int i = 0; i < 4; i++)
    {
        ivec2 sample_pixel = base + offsets[i];

        if (!is_fluid(sample_pixel))
            continue;

        ivec2 d = sample_pixel - anchor;

        // Reject samples across blocked corners.
        // 排除跨越封闭角落的样本。
        if (d.x != 0 && d.y != 0 &&
            !is_fluid(anchor + ivec2(d.x, 0)) &&
            !is_fluid(anchor + ivec2(0, d.y)))
            continue;

        vec2 velocity =
            imageLoad(velocity_input, sample_pixel).xy;

        velocity = apply_boundary(velocity, sample_pixel);

        result += velocity * weights[i];
        total_weight += weights[i];
    }

    if (total_weight > 0.00001)
        return result / total_weight;

    return apply_boundary(
        imageLoad(velocity_input, fallback).xy,
        fallback
    );
}


void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    ivec2 resolution = imageSize(velocity_output);

    if (any(greaterThanEqual(pixel, resolution)))
        return;

    // Keep solid cells stationary.
    // 保持固体单元格静止。
    if (!is_fluid(pixel))
    {
        imageStore(velocity_output, pixel, vec4(0.0));
        return;
    }

    float dt = params.time_data.x;
    float dissipation = params.time_data.z;

    vec2 velocity =
        imageLoad(velocity_input, pixel).xy;

    velocity = apply_boundary(velocity, pixel);

    // Perform obstacle-aware backtracing.
    // 执行考虑障碍物的反向追踪。
    vec2 previous_position = trace_back(
        pixel, vec2(pixel) - velocity * dt
    );

    vec2 new_velocity = sample_velocity(
        previous_position, pixel
    );

    // Apply velocity dissipation.
    // 应用速度耗散。
    new_velocity *= exp(-dissipation * dt);

    // Enforce solid boundary conditions.
    // 应用固体边界条件。
    new_velocity = apply_boundary(new_velocity, pixel);

    imageStore(velocity_output, pixel,
        vec4(new_velocity, 0.0, 0.0));
}