#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

// Previous density field.
// 上一次模拟的密度场。
layout(rgba16f, set = 0, binding = 0)
uniform readonly image2D input_density;

// Updated density field.
// 更新后的密度场。
layout(rgba16f, set = 0, binding = 1)
uniform writeonly image2D output_density;

// Velocity field.
// 速度场。
layout(rg16f, set = 0, binding = 2)
uniform readonly image2D velocity_texture;


void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    ivec2 resolution = imageSize(output_density);

    // Prevent out-of-bounds access.
    // 防止越界访问。
    if (any(greaterThanEqual(pixel, resolution)))
    {
        return;
    }

    // Read the velocity at the current cell.
    // 读取当前网格的速度向量。
    vec2 velocity = imageLoad(velocity_texture, pixel).xy;

    // Trace backward according to the velocity.
    // 根据速度向量向后追踪。
    ivec2 source_pixel = pixel - ivec2(round(velocity));

    // Wrap around the simulation boundary.
    // 在模拟边界处进行循环处理。
    source_pixel = (source_pixel + resolution) % resolution;

    // Read density from the previous simulation step.
    // 读取上一次模拟的密度数据。
    vec4 density = imageLoad(input_density, source_pixel);

    // Write the updated density.
    // 写入更新后的密度数据。
    imageStore(output_density, pixel, density);
}