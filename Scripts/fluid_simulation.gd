extends Node2D

# Simulation resolution.
# 模拟分辨率。
const RESOLUTION := 256


# GPU resources.
# GPU资源。
var rd: RenderingDevice
var shader: RID
var pipeline: RID
var density_texture: RID
var uniform_set: RID


# Texture resource used for visualization.
# 用于显示计算结果的贴图资源。
var display_texture: Texture2DRD


func _ready():

	# Initialize GPU resources on the rendering thread.
	# 在渲染线程中初始化GPU资源。
	RenderingServer.call_on_render_thread(_initialize_gpu)


func _initialize_gpu():

	# ==================================================
	# 1. Get Main RenderingDevice
	# 1. 获取主渲染设备
	# ==================================================

	rd = RenderingServer.get_rendering_device()


	# ==================================================
	# 2. Load Compute Shader
	# 2. 加载计算着色器
	# ==================================================

	var shader_file: RDShaderFile = load(
        "res://shaders/initialize_density.glsl"
	)

	var shader_spirv := shader_file.get_spirv()

	shader = rd.shader_create_from_spirv(shader_spirv)


	# ==================================================
	# 3. Describe Texture Format
	# 3. 描述贴图的格式
	# ==================================================

	var texture_format := RDTextureFormat.new()

	# Use 16-bit floating-point RGBA channels.
	# 使用16位浮点数RGBA通道。
	texture_format.format = \
		RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT

	# Specify the texture type and resolution.
	# 指定贴图类型和分辨率。
	texture_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D
	texture_format.width = RESOLUTION
	texture_format.height = RESOLUTION
	texture_format.depth = 1
	texture_format.array_layers = 1
	texture_format.mipmaps = 1

	# Allow storage image access and texture sampling.
	# 允许通过Storage Image访问和贴图采样。
	texture_format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT |
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	)


	# ==================================================
	# 4. Create GPU Texture
	# 4. 创建GPU贴图
	# ==================================================

	density_texture = rd.texture_create(
		texture_format,
		RDTextureView.new(),
		[]
	)


	# ==================================================
	# 5. Bind Texture
	# 5. 绑定贴图资源
	# ==================================================

	var uniform := RDUniform.new()

	# Bind the texture as a storage image.
	# 将贴图作为Storage Image进行绑定。
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = 0
	uniform.add_id(density_texture)

	uniform_set = rd.uniform_set_create(
		[uniform],
		shader,
		0
	)


	# ==================================================
	# 6. Create Compute Pipeline
	# 6. 创建计算管线
	# ==================================================

	pipeline = rd.compute_pipeline_create(shader)


	# ==================================================
	# 7. Dispatch Compute Shader
	# 7. 调度计算着色器
	# ==================================================

	var compute_list := rd.compute_list_begin()

	rd.compute_list_bind_compute_pipeline(
		compute_list,
		pipeline
	)

	rd.compute_list_bind_uniform_set(
		compute_list,
		uniform_set,
		0
	)

	# Calculate the number of workgroups.
	# 计算所需的工作组数量。
	var groups := ceili(float(RESOLUTION) / 8.0)

	rd.compute_list_dispatch(
		compute_list,
		groups,
		groups,
		1
	)

	rd.compute_list_end()


	# ==================================================
	# 8. Display Texture
	# 8. 显示贴图
	# ==================================================

	# Update the scene node on the main thread.
	# 在主线程中更新场景节点。
	call_deferred("_show_texture", density_texture)


func _show_texture(texture_rid: RID):

	# Wrap the existing GPU texture in a Texture2DRD.
	# 使用Texture2DRD包装已经存在的GPU贴图。
	display_texture = Texture2DRD.new()
	display_texture.texture_rd_rid = texture_rid

	# Assign the texture to the TextureRect node.
	# 将贴图赋予TextureRect节点。
	$TextureRect.texture = display_texture

	# Set the display size.
	# 设置显示尺寸。
	$TextureRect.size = Vector2(1024, 1024)


func _exit_tree():

	# Disconnect the display resource from the GPU texture.
	# 解除显示资源与底层GPU贴图之间的关联。
	if display_texture != null:
		display_texture.texture_rd_rid = RID()

	# Release GPU resources on the rendering thread.
	# 在渲染线程中释放GPU资源。
	RenderingServer.call_on_render_thread(_free_gpu_resources)


func _free_gpu_resources():

	# Make sure the rendering device exists.
	# 确保渲染设备存在。
	if rd == null:
		return

	# Release all allocated GPU resources.
	# 释放所有已分配的GPU资源。
	for resource in [uniform_set, pipeline, shader, density_texture]:
		if resource.is_valid():
			rd.free_rid(resource)
