#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;


layout(rg16f, set = 0, binding = 0)
uniform readonly image2D velocity_input;

layout(rg16f, set = 0, binding = 1)
uniform writeonly image2D velocity_output;

layout(r32f, set = 0, binding = 2)
uniform readonly image2D pressure_texture;

layout(r32f, set = 0, binding = 3)
uniform readonly image2D obstacle_texture;

layout(rg32f, set = 0, binding = 4)
uniform readonly image2D wall_velocity_texture;


// ============================================================
// Boundary Functions / 边界函数
// ============================================================

bool is_inside(ivec2 pixel)
{
    ivec2 size = imageSize(obstacle_texture);

    return all(greaterThanEqual(pixel, ivec2(0)))
        && all(lessThan(pixel, size));
}


bool is_fluid(ivec2 pixel)
{
    if (!is_inside(pixel))
    {
        return false;
    }

    return imageLoad(
        obstacle_texture,
        pixel
    ).r < 0.5;
}


// ============================================================
// Face Projection / 界面压力投影
// ============================================================

float project_face(
    ivec2 owner,
    ivec2 neighbor,
    int axis
)
{
    // Keep the outer domain boundary stationary.
    // 保持模拟区域的外边界静止。
    if (!is_inside(owner) || !is_inside(neighbor))
    {
        return 0.0;
    }

    bool owner_fluid = is_fluid(owner);

    bool neighbor_fluid = is_fluid(neighbor);


    // Fluid-fluid interface.
    // 流体与流体的交界面。
    if (owner_fluid && neighbor_fluid)
    {
        float pressure_center = imageLoad(
            pressure_texture,
            owner
        ).r;

        float pressure_neighbor = imageLoad(
            pressure_texture,
            neighbor
        ).r;

        float velocity = imageLoad(
            velocity_input,
            owner
        )[axis];

        // Subtract the pressure gradient.
        // 减去压力梯度。
        return velocity
             - (pressure_neighbor - pressure_center);
    }


    // Fluid-solid interface.
    // 流体与固体的交界面。
    if (owner_fluid != neighbor_fluid)
    {
        // Enforce the moving wall boundary condition.
        // 强制应用运动边界条件。
        return imageLoad(
            wall_velocity_texture,
            owner
        )[axis];
    }


    // Solid-solid interface.
    // 固体与固体的交界面。
    return 0.0;
}


// ============================================================
// Main / 主函数
// ============================================================

void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);

    if (!is_inside(pixel))
    {
        return;
    }

    ivec2 right  = pixel + ivec2(1, 0);
    ivec2 bottom = pixel + ivec2(0, 1);


    // Project both stored velocity components.
    // 对两个存储的速度分量进行压力投影。
    vec2 velocity;

    velocity.x = project_face(
        pixel,
        right,
        0
    );

    velocity.y = project_face(
        pixel,
        bottom,
        1
    );


    // Store the projected velocity.
    // 保存压力投影后的速度。
    imageStore(
        velocity_output,
        pixel,
        vec4(velocity, 0.0, 0.0)
    );
}