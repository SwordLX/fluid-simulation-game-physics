#[compute]
#version 450

// Define an 8 x 8 workgroup.
// 定义一个8 × 8的工作组。
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

// Declare a writable 2D storage image.
// 声明一张可写入的二维存储贴图。
layout(rgba16f, set = 0, binding = 0) uniform writeonly image2D density_texture;

void main()
{
    // Get the current pixel coordinates.
    // 获取当前线程对应的像素坐标。
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);

    // Get the resolution of the texture.
    // 获取贴图的分辨率。
    ivec2 resolution = imageSize(density_texture);

    // Prevent out-of-bounds access.
    // 防止访问超出贴图范围的位置。
    if (any(greaterThanEqual(pixel, resolution)))
    {
        return;
    }

    // Convert pixel coordinates to normalized UV coordinates.
    // 将像素坐标转换为归一化UV坐标。
    vec2 uv = (vec2(pixel) + 0.5) / vec2(resolution);

    // Calculate the distance from the center.
    // 计算当前像素到中心点的距离。
    float dist = distance(uv, vec2(0.5));

    // Generate a soft circular density distribution.
    // 生成一个具有平滑边缘的圆形密度分布。
    float density = 1.0 - smoothstep(0.08, 0.2, dist);

    // Write the density value into the texture.
    // 将密度值写入贴图。
    imageStore(density_texture, pixel, vec4(vec3(density), 1.0));
}