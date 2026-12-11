shader_type canvas_item;
render_mode unshaded;


// Visualization intensity.
// 可视化强度。
uniform float debug_scale = 0.5;


void fragment()
{
    // Read the signed divergence value.
    // 读取带有正负号的散度数据。
    float divergence = texture(TEXTURE, UV).r;


    // Convert positive divergence to red.
    // 将正散度转换为红色。
    float positive = clamp(
        divergence * debug_scale, 0.0, 1.0
    );


    // Convert negative divergence to blue.
    // 将负散度转换为蓝色。
    float negative = clamp(
        -divergence * debug_scale, 0.0, 1.0
    );


    // Output the visualization color.
    // 输出可视化颜色。
    COLOR = vec4(positive, 0.0, negative, 1.0);
}