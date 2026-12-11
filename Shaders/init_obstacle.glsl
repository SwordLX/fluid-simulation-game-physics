#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;


// ============================================================
// Output Textures / 输出纹理
// ============================================================

layout(r32f, set = 0, binding = 0)
uniform writeonly image2D obstacle_texture;

layout(r32f, set = 0, binding = 1)
uniform writeonly image2D visual_texture;

layout(rg32f, set = 0, binding = 3)
uniform writeonly image2D wall_velocity_texture;


// ============================================================
// Obstacle Data / 障碍物数据
// ============================================================

struct Obstacle
{
    vec4 shape_data;
    vec4 motion_data;
};

layout(std430, set = 0, binding = 2)
readonly buffer ObstacleBuffer
{
    Obstacle obstacles[];
};


// ============================================================
// SDF Functions / 距离场函数
// ============================================================

// Sphere Obstacle
float sd_circle(vec2 p, float radius)
{
    return length(p) - radius;
}


float sd_box(vec2 p, vec2 half_size)
{
    vec2 q = abs(p) - half_size;

    return length(max(q, 0.0))
         + min(max(q.x, q.y), 0.0);
}

// Capsule Obstacles
float sd_capsule(
    vec2 p,
    vec2 a,
    vec2 b,
    float radius
)
{
    vec2 pa = p - a;
    vec2 ba = b - a;

    float h = clamp(
        dot(pa, ba) / dot(ba, ba),
        0.0,
        1.0
    );

    return length(pa - ba * h) - radius;
}


// Rotate a two-dimensional vector.
// 旋转二维向量。
vec2 rotate_2d(vec2 p, float angle)
{
    float c = cos(angle);
    float s = sin(angle);

    return vec2(
        c * p.x - s * p.y,
        s * p.x + c * p.y
    );
}


// ============================================================
// SDF Operations / 距离场运算
// ============================================================

float op_union(float a, float b)
{
    return min(a, b);
}


float op_intersection(float a, float b)
{
    return max(a, b);
}


float op_subtraction(float a, float b)
{
    return max(a, -b);
}


// ============================================================
// Shape Evaluation / 形状计算
// ============================================================

float evaluate_shape(
    vec2 p,
    float radius,
    int shape_id
)
{
    // Shape 0: Circle / 圆形
    if (shape_id == 0)
    {
        return sd_circle(p, radius);
    }

    // Shape 1: Box / 矩形
    if (shape_id == 1)
    {
        p = rotate_2d(p, radians(-25.0));

        return sd_box(
            p,
            vec2(radius, radius * 0.65)
        );
    }

    // Shape 2: Capsule / 胶囊体
    if (shape_id == 2)
    {
        p = rotate_2d(p, radians(-35.0));

        return sd_capsule(
            p,
            vec2(0.0, -radius * 0.9),
            vec2(0.0,  radius * 0.9),
            radius * 0.5
        );
    }

    // Shape 3: Union / 并集
    if (shape_id == 3)
    {
        float a = sd_circle(
            p - vec2(-0.6, -0.45) * radius,
            radius * 0.7
        );

        float b = sd_circle(
            p - vec2(0.6, -0.45) * radius,
            radius * 0.7
        );

        float c = sd_circle(
            p - vec2(0.0, 0.5) * radius,
            radius * 0.85
        );

        return op_union(op_union(a, b), c);
    }

    // Shape 4: Ring / 圆环
    if (shape_id == 4)
    {
        float outer = sd_circle(p, radius);

        float inner = sd_circle(
            p,
            radius * 0.6
        );

        return op_subtraction(outer, inner);
    }

    // Shape 5: Crescent / 月牙
    if (shape_id == 5)
    {
        float a = sd_circle(p, radius);

        float b = sd_circle(
            p - vec2(0.55, -0.35) * radius,
            radius * 0.85
        );

        return op_subtraction(a, b);
    }

    // Shape 6: Intersection / 交集
    if (shape_id == 6)
    {
        float a = sd_circle(
            p - vec2(-0.45, 0.0) * radius,
            radius
        );

        float b = sd_circle(
            p - vec2(0.45, 0.0) * radius,
            radius
        );

        return op_intersection(a, b);
    }

    return 1e10;
}


// ============================================================
// Obstacle Evaluation / 障碍物计算
// ============================================================

float evaluate_obstacle(
    vec2 position,
    Obstacle obstacle
)
{
    vec2 center = obstacle.shape_data.xy;
    float radius = obstacle.shape_data.z;

    int shape_id = int(obstacle.shape_data.w);

    float angle = obstacle.motion_data.x;

    // Transform into obstacle local space.
    // 转换到障碍物局部空间。
    vec2 p = rotate_2d(
        position - center,
        -angle
    );

    return evaluate_shape(
        p,
        radius,
        shape_id
    );
}


// Evaluate the scene and identify the closest obstacle.
// 计算整个距离场，并记录最近的障碍物编号。
float evaluate_scene(
    vec2 position,
    out int obstacle_id
)
{
    float distance_value = 1e10;

    obstacle_id = -1;

    for (int i = 0; i < obstacles.length(); i++)
    {
        if (obstacles[i].shape_data.z <= 0.0)
        {
            continue;
        }

        float d = evaluate_obstacle(
            position,
            obstacles[i]
        );

        if (d < distance_value)
        {
            distance_value = d;
            obstacle_id = i;
        }
    }

    return distance_value;
}


// ============================================================
// Obstacle Velocity / 障碍物速度
// ============================================================

vec2 get_obstacle_velocity(
    vec2 position,
    int obstacle_id
)
{
    if (obstacle_id < 0)
    {
        return vec2(0.0);
    }

    Obstacle obstacle = obstacles[obstacle_id];

    vec2 center = obstacle.shape_data.xy;

    // Linear velocity.
    // 线速度。
    vec2 linear_velocity =
        obstacle.motion_data.yz;

    // Angular velocity.
    // 角速度。
    float angular_velocity =
        obstacle.motion_data.w;

    // Offset from the obstacle center.
    // 相对于障碍物中心的偏移。
    vec2 r = position - center;

    // Calculate angular velocity at this position.
    // 计算当前位置由旋转产生的速度。
    vec2 rotational_velocity =
        angular_velocity * vec2(-r.y, r.x);

    // Combine translation and rotation.
    // 组合平移与旋转速度。
    return linear_velocity + rotational_velocity;
}


// ============================================================
// Wall Face Velocity / 边界面速度
// ============================================================

float get_wall_face_velocity(
    vec2 position,
    vec2 direction,
    bool center_solid,
    int center_id,
    int axis
)
{
    int neighbor_id;

    float neighbor_distance = evaluate_scene(
        position + direction,
        neighbor_id
    );

    bool neighbor_solid = neighbor_distance <= 0.0;

    // Only fluid-solid interfaces require wall velocity.
    // 只有流体与固体的交界面需要边界速度。
    if (center_solid == neighbor_solid)
    {
        return 0.0;
    }

    // Identify the solid obstacle at the interface.
    // 确定交界面所属的固体障碍物。
    int solid_id = center_solid
        ? center_id
        : neighbor_id;

    // Evaluate velocity at the face center.
    // 计算交界面中心位置的速度。
    vec2 face_position =
        position + direction * 0.5;

    vec2 velocity = get_obstacle_velocity(
        face_position,
        solid_id
    );

    // Return the normal velocity component.
    // 返回法线方向的速度分量。
    return velocity[axis];
}


// ============================================================
// Main / 主函数
// ============================================================

void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);

    ivec2 sim_size = imageSize(obstacle_texture);

    ivec2 visual_size = imageSize(visual_texture);


    // --------------------------------------------------------
    // Simulation Fields / 模拟场
    // --------------------------------------------------------

    if (all(lessThan(pixel, sim_size)))
    {
        vec2 position = vec2(pixel) + 0.5;

        int obstacle_id;

        float d = evaluate_scene(
            position,
            obstacle_id
        );

        bool is_solid = d <= 0.0;

        float mask = is_solid ? 1.0 : 0.0;

        // Store the binary collision mask.
        // 保存二值碰撞遮罩。
        imageStore(
            obstacle_texture,
            pixel,
            vec4(mask, 0.0, 0.0, 1.0)
        );


        // Calculate velocity at right and bottom faces.
        // 计算右侧面与下侧面的边界速度。
        vec2 wall_velocity = vec2(0.0);

        if (pixel.x + 1 < sim_size.x)
        {
            wall_velocity.x = get_wall_face_velocity(
                position,
                vec2(1.0, 0.0),
                is_solid,
                obstacle_id,
                0
            );
        }

        if (pixel.y + 1 < sim_size.y)
        {
            wall_velocity.y = get_wall_face_velocity(
                position,
                vec2(0.0, 1.0),
                is_solid,
                obstacle_id,
                1
            );
        }

        // Store the face-based wall velocity.
        // 保存基于交界面的边界速度。
        imageStore(
            wall_velocity_texture,
            pixel,
            vec4(wall_velocity, 0.0, 0.0)
        );
    }


    // --------------------------------------------------------
    // Visualization / 可视化
    // --------------------------------------------------------

    if (all(lessThan(pixel, visual_size)))
    {
        vec2 scale =
            vec2(sim_size) / vec2(visual_size);

        vec2 position =
            (vec2(pixel) + 0.5) * scale;

        int obstacle_id;

        float d = evaluate_scene(
            position,
            obstacle_id
        );

        // Calculate anti-aliased coverage.
        // 计算抗锯齿覆盖率。
        float aa = 0.5 * max(scale.x, scale.y);

        float coverage =
            1.0 - smoothstep(-aa, aa, d);

        imageStore(
            visual_texture,
            pixel,
            vec4(coverage, 0.0, 0.0, 1.0)
        );
    }
}