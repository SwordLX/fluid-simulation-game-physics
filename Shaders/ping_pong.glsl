#[compute]
#version 450

// Define the workgroup size.
// 定义工作组大小。
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

// Input texture containing the previous simulation result.
// 输入贴图，存储上一次的模拟结果。
layout(rgba16f, set = 0, binding = 0)
uniform readonly image2D input_texture;

// Output texture containing the new simulation result.
// 输出贴图，存储新的模拟结果。
layout(rgba16f, set = 0, binding = 1)
uniform writeonly image2D output_texture;


void main()
{
    // Get the current pixel coordinates.
    // 获取当前线程对应的像素坐标。
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);

    ivec2 resolution = imageSize(output_texture);

    // Prevent out-of-bounds access.
    // 防止越界访问。
    if (any(greaterThanEqual(pixel, resolution)))
    {
        return;
    }

    // Move the image one pixel to the right.
    // 将图像向右移动一个像素。
    ivec2 source_pixel = pixel - ivec2(1, 0);

    // Wrap around the horizontal boundary.
    // 超出水平边界后从另一侧重新出现。
    source_pixel.x = (source_pixel.x + resolution.x)
                     % resolution.x;

    // Read the previous result.
    // 读取上一次的计算结果。
    vec4 color = imageLoad(input_texture, source_pixel);

    // Write the new result.
    // 写入新的计算结果。
    imageStore(output_texture, pixel, color);
}