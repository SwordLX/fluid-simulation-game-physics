extends Node2D


# Simulation and display resolution.
# 模拟分辨率与显示分辨率。
const RESOLUTION := 256
const DISPLAY_SIZE := 1024
const WORKGROUP_SIZE := 8


# Main rendering device.
# 主渲染设备。
var rd: RenderingDevice


# Initialization shader and pipeline.
# 初始化着色器与计算管线。
var init_shader: RID
var init_pipeline: RID
var init_uniform_set: RID


# Ping-pong shader and pipeline.
# Ping-Pong着色器与计算管线。
var ping_shader: RID
var ping_pipeline: RID


# Two density textures.
# 两张密度贴图。
var textures: Array[RID] = [RID(), RID()]


# Two sets of resource bindings.
# 两套资源绑定关系。
var ping_uniform_sets: Array[RID] = [RID(), RID()]


# Index of the current input texture.
# 当前输入贴图的索引。
var read_index := 0


# Texture used for visualization.
# 用于显示模拟结果的贴图资源。
var display_texture: Texture2DRD


# Prevent multiple pending simulation requests.
# 防止多个尚未处理的模拟请求堆积。
var step_pending := true


# ==================================================
# 1. Initialization Entry
# 1. 初始化入口
# ==================================================

func _ready():

	# Disable per-frame updates during initialization.
	# 初始化期间禁用每帧更新。
	set_process(false)

	display_texture = Texture2DRD.new()

	# Initialize GPU resources on the rendering thread.
	# 在渲染线程中初始化GPU资源。
	RenderingServer.call_on_render_thread(_initialize_gpu)


# ==================================================
# 2. Initialize GPU Resources
# 2. 初始化GPU资源
# ==================================================

func _initialize_gpu():

	rd = RenderingServer.get_rendering_device()

	# Load the initialization shader.
	# 加载初始化着色器。
	init_shader = _load_shader(
        "res://shaders/initialize_density.glsl"
	)

	init_pipeline = rd.compute_pipeline_create(init_shader)

	# Load the ping-pong shader.
	# 加载Ping-Pong着色器。
	ping_shader = _load_shader(
        "res://shaders/ping_pong.glsl"
	)

	ping_pipeline = rd.compute_pipeline_create(ping_shader)

	# Create Texture A and Texture B.
	# 创建Texture A和Texture B。
	textures[0] = _create_texture()
	textures[1] = _create_texture()

	# Create the uniform set for initialization.
	# 创建初始化所需要的Uniform Set。
	init_uniform_set = rd.uniform_set_create(
		[_create_image_uniform(textures[0], 0)],
		init_shader,
		0
	)

	# Uniform Set 0: Read A, Write B.
	# 资源绑定集合0：读取A，写入B。
	ping_uniform_sets[0] = rd.uniform_set_create(
		[
			_create_image_uniform(textures[0], 0),
			_create_image_uniform(textures[1], 1)
		],
		ping_shader,
		0
	)

	# Uniform Set 1: Read B, Write A.
	# 资源绑定集合1：读取B，写入A。
	ping_uniform_sets[1] = rd.uniform_set_create(
		[
			_create_image_uniform(textures[1], 0),
			_create_image_uniform(textures[0], 1)
		],
		ping_shader,
		0
	)

	# Initialize Texture A.
	# 初始化Texture A中的密度数据。
	_dispatch(init_pipeline, init_uniform_set)

	# Display the initial texture.
	# 显示初始化后的贴图。
	call_deferred("_publish_texture", textures[0])


# ==================================================
# 3. Load Shader
# 3. 加载着色器
# ==================================================

func _load_shader(path: String) -> RID:

	var shader_file: RDShaderFile = load(path)
	var shader_spirv := shader_file.get_spirv()

	return rd.shader_create_from_spirv(shader_spirv)


# ==================================================
# 4. Create GPU Texture
# 4. 创建GPU贴图
# ==================================================

func _create_texture() -> RID:

	var texture_format := RDTextureFormat.new()

	texture_format.format = \
		RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT

	texture_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D
	texture_format.width = RESOLUTION
	texture_format.height = RESOLUTION
	texture_format.depth = 1
	texture_format.array_layers = 1
	texture_format.mipmaps = 1

	texture_format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT |
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	)

	return rd.texture_create(
		texture_format,
		RDTextureView.new(),
		[]
	)


# ==================================================
# 5. Create Image Uniform
# 5. 创建贴图资源绑定
# ==================================================

func _create_image_uniform(
	texture_rid: RID,
	binding_index: int
) -> RDUniform:

	var uniform := RDUniform.new()

	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding_index
	uniform.add_id(texture_rid)

	return uniform


# ==================================================
# 6. Dispatch Compute Shader
# 6. 调度计算着色器
# ==================================================

func _dispatch(
	pipeline: RID,
	uniform_set: RID
):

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

	var groups := ceili(
		float(RESOLUTION) / float(WORKGROUP_SIZE)
	)

	rd.compute_list_dispatch(
		compute_list,
		groups,
		groups,
		1
	)

	rd.compute_list_end()


# ==================================================
# 7. Per-Frame Update
# 7. 每帧更新
# ==================================================

func _process(_delta: float):

	# Skip if a previous step is still pending.
	# 如果上一次更新请求尚未处理，则跳过。
	if step_pending:
		return

	step_pending = true

	# Schedule the next simulation step.
	# 调度下一次模拟更新。
	RenderingServer.call_on_render_thread(_simulate)


# ==================================================
# 8. Simulation Step
# 8. 模拟更新
# ==================================================

func _simulate():

	# Calculate the output texture index.
	# 计算输出贴图的索引。
	var write_index := 1 - read_index

	# Execute the ping-pong compute shader.
	# 执行Ping-Pong计算着色器。
	_dispatch(
		ping_pipeline,
		ping_uniform_sets[read_index]
	)

	# Swap the input and output roles.
	# 交换输入贴图与输出贴图的职责。
	read_index = write_index

	# Publish the latest simulation result.
	# 将最新的模拟结果交给显示系统。
	call_deferred("_publish_texture", textures[read_index])


# ==================================================
# 9. Display Texture
# 9. 显示贴图
# ==================================================

func _publish_texture(texture_rid: RID):

	if not is_inside_tree():
		return

	# Update the existing Texture2DRD resource.
	# 更新已经存在的Texture2DRD资源。
	display_texture.texture_rd_rid = texture_rid

	# Assign the resource on the first update.
	# 第一次更新时赋予TextureRect贴图资源。
	if $TextureRect.texture != display_texture:

		$TextureRect.texture = display_texture
		$TextureRect.size = Vector2(
			DISPLAY_SIZE,
			DISPLAY_SIZE
		)

	# Allow the next simulation request.
	# 允许发起下一次模拟请求。
	step_pending = false

	set_process(true)


# ==================================================
# 10. Release GPU Resources
# 10. 释放GPU资源
# ==================================================

func _exit_tree():

	set_process(false)

	if display_texture != null:
		display_texture.texture_rd_rid = RID()

	RenderingServer.call_on_render_thread(
		_free_gpu_resources
	)


func _free_gpu_resources():

	if rd == null:
		return

	for resource in [
		init_uniform_set,
		ping_uniform_sets[0],
		ping_uniform_sets[1],
		init_pipeline,
		ping_pipeline,
		init_shader,
		ping_shader,
		textures[0],
		textures[1]
	]:

		if resource.is_valid():
			rd.free_rid(resource)
