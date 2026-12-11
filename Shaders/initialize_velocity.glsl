#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rg16f, set = 0, binding = 0)
uniform writeonly image2D velocity_texture;


const float PI = 3.14159265359;

// Global velocity magnitude.
// 全局速度强度。
const float FLOW_SPEED = 60.0;


// ==================================================
// 1. Uniform Flow
// 1. 均匀流动
// ==================================================

vec2 uniform_flow(vec2 direction)
{
    return direction;
}


// ==================================================
// 2. Vortex Flow
// 2. 旋涡流动
// ==================================================

vec2 vortex_flow(vec2 p)
{
    // Rotate the position vector by 90 degrees.
    // 将位置向量旋转90度。
    vec2 tangent = vec2(-p.y, p.x);

    // Reduce velocity near the vortex center.
    // 降低旋涡中心附近的速度。
    return tangent / max(length(p), 0.2);
}


// ==================================================
// 3. Radial Outflow
// 3. 径向扩散
// ==================================================

vec2 radial_outflow(vec2 p)
{
    // Flow outward from the center.
    // 从中心向外流动。
    return p / max(length(p), 0.2);
}


// ==================================================
// 4. Radial Inflow
// 4. 径向汇聚
// ==================================================

vec2 radial_inflow(vec2 p)
{
    // Flow inward toward the center.
    // 从外围向中心流动。
    return -p / max(length(p), 0.2);
}


// ==================================================
// 5. Shear Flow
// 5. 剪切流动
// ==================================================

vec2 shear_flow(vec2 p)
{
    // Horizontal velocity varies with vertical position.
    // 水平速度随垂直位置变化。
    return vec2(p.y, 0.0);
}


// ==================================================
// 6. Sine Wave Flow
// 6. 正弦波流动
// ==================================================

vec2 sine_wave_flow(vec2 uv)
{
    // Generate a periodic vertical velocity.
    // 生成周期性变化的垂直速度。
    float wave = sin(uv.x * PI * 4.0);

    return vec2(1.0, wave);
}


// ==================================================
// 7. Saddle Flow
// 7. 鞍点流动
// ==================================================

vec2 saddle_flow(vec2 p)
{
    // Expand along X and compress along Y.
    // 沿X轴扩散，同时沿Y轴汇聚。
    return vec2(p.x, -p.y);
}


// ==================================================
// Main Function
// 主函数
// ==================================================

void main()
{
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    ivec2 resolution = imageSize(velocity_texture);

    // Prevent out-of-bounds access.
    // 防止越界访问。
    if (any(greaterThanEqual(pixel, resolution)))
    {
        return;
    }

    // Convert pixel coordinates to UV coordinates [0, 1].
    // 将像素坐标转换为[0, 1]范围的UV坐标。
    vec2 uv = (vec2(pixel) + 0.5) / vec2(resolution);

    // Convert UV to centered coordinates [-1, 1].
    // 将UV转换为以中心为原点的[-1, 1]坐标。
    vec2 p = uv * 2.0 - 1.0;


    // ==================================================
    // Select Velocity Field
    // 选择速度场
    // ==================================================

    //vec2 velocity = uniform_flow(vec2(0.0, -1.0));

    // vec2 velocity = vortex_flow(p);
    vec2 velocity = radial_outflow(p);
    //vec2 velocity = radial_inflow(p);
    // vec2 velocity = shear_flow(p);
    // vec2 velocity = sine_wave_flow(uv);
    // vec2 velocity = saddle_flow(p);


    // Apply global velocity strength.
    // 应用全局速度强度。
    velocity *= FLOW_SPEED;

    // Store the velocity in the RG channels.
    // 将速度向量存储在RG通道中。
    imageStore(
        velocity_texture,
        pixel,
        vec4(velocity, 0.0, 0.0)
    );
}