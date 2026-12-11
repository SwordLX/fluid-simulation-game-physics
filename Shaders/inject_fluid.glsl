#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;


// ============================================================
// Textures / 纹理
// ============================================================

layout(rgba16f, set = 0, binding = 0)
uniform image2D density_texture;

layout(rg16f, set = 0, binding = 1)
uniform image2D velocity_texture;

layout(r32f, set = 0, binding = 2)
uniform readonly image2D obstacle_texture;


// ============================================================
// Push Constants / 推送常量
// ============================================================

layout(push_constant, std430) uniform InjectionParams
{
    // XY: Mouse position.
    // ZW: Mouse velocity.
    // XY：鼠标位置。
    // ZW：鼠标速度。
    vec4 mouse_data;

    // X: Brush radius.
    // Y: Density strength.
    // Z: Velocity strength.
    // W: Delta time.
    // X：笔刷半径。
    // Y：密度注入强度。
    // Z：速度注入强度。
    // W：时间步长。
    vec4 brush_data;

    // RGB: Injection color.
    // A: Reserved.
    // RGB：注入颜色。
    // A：预留通道。
    vec4 color_data;

} params;


// ============================================================
// Boundary Functions / 边界函数
// ============================================================

bool is_fluid(ivec2 pixel)
{
    ivec2 size = imageSize(obstacle_texture);

    if (any(lessThan(pixel, ivec2(0))) ||
        any(greaterThanEqual(pixel, size)))
    {
        return false;
    }

    return imageLoad(
        obstacle_texture,
        pixel
    ).r < 0.5;
}


// ============================================================
// Main / 主函数
// ============================================================

void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);

    ivec2 size = imageSize(density_texture);

    if (any(greaterThanEqual(pixel, size)))
    {
        return;
    }


    // Clear density and velocity inside obstacles.
    // 清除障碍物内部的密度与速度。
    if (!is_fluid(pixel))
    {
        imageStore(
            density_texture,
            pixel,
            vec4(0.0, 0.0, 0.0, 1.0)
        );

        imageStore(
            velocity_texture,
            pixel,
            vec4(0.0)
        );

        return;
    }


    // Read injection parameters.
    // 读取注入参数。
    vec2 mouse_position = params.mouse_data.xy;

    vec2 mouse_velocity = params.mouse_data.zw;

    float radius = params.brush_data.x;

    float density_strength = params.brush_data.y;

    float velocity_strength = params.brush_data.z;

    float delta_time = params.brush_data.w;

    vec3 injection_color = params.color_data.rgb;


    // Calculate the distance to the mouse position.
    // 计算当前位置到鼠标位置的距离。
    float distance_to_mouse = length(
        vec2(pixel) - mouse_position
    );

    if (distance_to_mouse >= radius)
    {
        return;
    }


    // Calculate smooth brush falloff.
    // 计算平滑的笔刷衰减。
    float weight = 1.0 - smoothstep(
        0.0,
        radius,
        distance_to_mouse
    );


    // ========================================================
    // Color Injection / 颜色注入
    // ========================================================

    vec4 density = imageLoad(
        density_texture,
        pixel
    );

    // Add colored dye to the existing density field.
    // 将彩色颜料注入现有的密度场。
    density.rgb +=
        injection_color *
        density_strength *
        weight *
        delta_time;

    // Clamp density values.
    // 限制密度数值范围。
    density.rgb = clamp(
        density.rgb,
        vec3(0.0),
        vec3(1.0)
    );

    density.a = 1.0;

    imageStore(
        density_texture,
        pixel,
        density
    );


    // ========================================================
    // Velocity Injection / 速度注入
    // ========================================================

    vec2 velocity = imageLoad(
        velocity_texture,
        pixel
    ).xy;

    velocity +=
        mouse_velocity *
        velocity_strength *
        weight *
        delta_time;


    // Prevent injection through blocked faces.
    // 防止鼠标注入速度穿过被阻挡的交界面。
    if (!is_fluid(pixel + ivec2(1, 0)))
    {
        velocity.x = 0.0;
    }

    if (!is_fluid(pixel + ivec2(0, 1)))
    {
        velocity.y = 0.0;
    }


    imageStore(
        velocity_texture,
        pixel,
        vec4(velocity, 0.0, 0.0)
    );
}