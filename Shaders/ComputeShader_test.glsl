#[compute]
#version 450

// Notice: We can not directly create GLSL file within file system inside the engine.
// We have to use VS code or other IDE to open the project and create GLSL files there.
// I wrote comments in English and Chinese， just focus on the ones you can read.

// Define the number of threads in each workgroup.
// 定义每个工作组中的线程数量。
layout(local_size_x = 4, local_size_y = 1, local_size_z = 1) in;

// Declare a readable and writable storage buffer.
// 声明一个可读写的存储缓冲区。
layout(set = 0, binding = 0, std430) buffer DataBuffer
{
    // Store floating-point values.
    // 存储浮点数数据。
    float values[];
} data_buffer;

// Compute shader entry point.
// 计算着色器的入口函数。
void main()
{
    // Get the unique global index of the current thread.
    // 获取当前线程的唯一全局索引。
    uint index = gl_GlobalInvocationID.x;

    // Read the corresponding value, add 5, and write it back.
    // 读取对应位置的数值，将其加上5，再写回缓冲区。
    data_buffer.values[index] += 5.0;
}