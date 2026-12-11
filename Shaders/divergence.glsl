#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;


layout(rg16f, set = 0, binding = 0)
uniform readonly image2D velocity_texture;

layout(r32f, set = 0, binding = 1)
uniform writeonly image2D divergence_texture;

layout(r32f, set = 0, binding = 2)
uniform readonly image2D obstacle_texture;

layout(rg32f, set = 0, binding = 3)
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
// Face Velocity / 界面速度
// ============================================================

float get_face_velocity(
    ivec2 owner,
    ivec2 neighbor,
    int axis
)
{
    // The simulation domain has stationary outer walls.
    // 模拟区域的外边界保持静止。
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
        return imageLoad(
            velocity_texture,
            owner
        )[axis];
    }

    // Fluid-solid interface.
    // 流体与固体的交界面。
    if (owner_fluid != neighbor_fluid)
    {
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

    // Solid cells do not participate in pressure solving.
    // 固体网格不参与压力求解。
    if (!is_fluid(pixel))
    {
        imageStore(
            divergence_texture,
            pixel,
            vec4(0.0)
        );

        return;
    }

    ivec2 right  = pixel + ivec2(1, 0);
    ivec2 left   = pixel - ivec2(1, 0);

    ivec2 bottom = pixel + ivec2(0, 1);
    ivec2 top    = pixel - ivec2(0, 1);


    // Read velocities at all four faces.
    // 读取四个交界面的速度。
    float velocity_right = get_face_velocity(
        pixel,
        right,
        0
    );

    float velocity_left = get_face_velocity(
        left,
        pixel,
        0
    );

    float velocity_bottom = get_face_velocity(
        pixel,
        bottom,
        1
    );

    float velocity_top = get_face_velocity(
        top,
        pixel,
        1
    );


    // Calculate divergence using the face fluxes.
    // 根据交界面通量计算散度。
    float divergence =
          velocity_right - velocity_left
        + velocity_bottom - velocity_top;


    imageStore(
        divergence_texture,
        pixel,
        vec4(divergence, 0.0, 0.0, 0.0)
    );
}