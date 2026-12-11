extends Node2D


# ============================================================
# Simulation Settings / 模拟设置
# ============================================================

# Simulation and display resolution.
# 模拟分辨率和显示分辨率。
const RESOLUTION := 256
const DISPLAY_SIZE := 2048
const WORKGROUP_SIZE := 8

# Number of Jacobi iterations.
# Jacobi 迭代次数。
const PRESSURE_ITERATIONS := 1000

# Enable or disable pressure projection.
# 启用或禁用压力投影。
const ENABLE_PROJECTION := true

# Debug visualization settings.
# Debug 可视化设置。
const SHOW_DIVERGENCE := false
const SHOW_PRESSURE := false

# Freeze the simulation after initialization.
# 在初始化完成后冻结模拟。
const FREEZE_SIMULATION := false

# Start with an empty and stationary fluid field.
# 从空白且静止的流体场开始模拟。
const START_EMPTY := true

# ============================================================
# Dissipation Settings / 耗散设置
# ============================================================

# Density decay rate per second.
# 每秒的密度耗散率。
const DENSITY_DISSIPATION := 0.01

# Velocity decay rate per second.
# 每秒的速度耗散率。
const VELOCITY_DISSIPATION := 0.05

# ============================================================
# Mouse Interaction Settings / 鼠标交互设置
# ============================================================

# Mouse influence radius in grid cells.
# 鼠标影响半径，单位为网格单元。
const BRUSH_RADIUS := 12.0

# Density injection rate.
# 密度注入速率。
const DENSITY_STRENGTH := 5.0

# Velocity injection strength.
# 速度注入强度。
const VELOCITY_STRENGTH := 8.0

# Maximum mouse velocity in cells per second.
# 最大鼠标速度，单位为网格单元每秒。
const MAX_MOUSE_SPEED := 1000.0

# ============================================================
# Vorticity Settings / 涡量设置
# ============================================================

# Strength of vorticity confinement.
# 涡量约束强度。
const VORTICITY_STRENGTH := 10.0


# Shared obstacle texture owned by ObstacleField.
# 由 ObstacleField 管理的共享障碍物纹理。
var obstacle_texture: RID

# ============================================================
# Rendering Device / 渲染设备
# ============================================================

var rd: RenderingDevice


# ============================================================
# Density Initialization / 密度场初始化
# ============================================================

var init_shader: RID
var init_pipeline: RID
var init_uniform_set: RID


# ============================================================
# Velocity Initialization / 速度场初始化
# ============================================================

var velocity_shader: RID
var velocity_pipeline: RID
var velocity_uniform_set: RID


# ============================================================
# Density Advection / 密度平流
# ============================================================

var ping_shader: RID
var ping_pipeline: RID

var ping_uniform_sets: Array[RID] = [
	RID(), RID(), RID(), RID()
]


# ============================================================
# Velocity Advection / 速度平流
# ============================================================

var velocity_advect_shader: RID
var velocity_advect_pipeline: RID

var velocity_advect_uniform_sets: Array[RID] = [
	RID(), RID()
]


# ============================================================
# Divergence / 散度计算
# ============================================================

var divergence_shader: RID
var divergence_pipeline: RID

var divergence_uniform_sets: Array[RID] = [
	RID(), RID()
]


# ============================================================
# Pressure Solver / 压力求解
# ============================================================

var pressure_shader: RID
var pressure_pipeline: RID

var pressure_uniform_sets: Array[RID] = [
	RID(), RID()
]

# ============================================================
# Pressure Projection / 压力投影
# ============================================================

var projection_shader: RID
var projection_pipeline: RID

var projection_uniform_sets: Array[RID] = [
	RID(), RID(), RID(), RID()
]

# ============================================================
# Mouse Injection / 鼠标注入
# ============================================================

var injection_shader: RID
var injection_pipeline: RID

var injection_uniform_sets: Array[RID] = [
	RID(), RID(), RID(), RID()
]

# Current mouse injection color.
# 当前鼠标注入颜色。
var injection_color := Color.WHITE

# ============================================================
# Curl / 旋度计算
# ============================================================

var curl_shader: RID
var curl_pipeline: RID

var curl_uniform_sets: Array[RID] = [
	RID(), RID()
]


# ============================================================
# Vorticity Confinement / 涡量约束
# ============================================================

var vorticity_shader: RID
var vorticity_pipeline: RID

var vorticity_uniform_sets: Array[RID] = [
	RID(), RID()
]

# ============================================================
# GPU Textures / GPU 纹理
# ============================================================

# Density ping-pong textures.
# 密度场的 Ping-Pong 纹理。
var textures: Array[RID] = [
	RID(), RID()
]

# Velocity ping-pong textures.
# 速度场的 Ping-Pong 纹理。
var velocity_textures: Array[RID] = [
	RID(), RID()
]

# Divergence texture.
# 散度纹理。
var divergence_texture: RID

# Pressure ping-pong textures.
# 压力场的 Ping-Pong 纹理。
var pressure_textures: Array[RID] = [
	RID(), RID()
]

# Vorticity texture.
# 涡量纹理。
var curl_texture: RID

# Shared wall velocity texture from ObstacleField.
# 来自 ObstacleField 的共享边界速度纹理。
var wall_velocity_texture: RID

# ============================================================
# Simulation State / 模拟状态
# ============================================================

var read_index := 0
var velocity_read_index := 0
var pressure_read_index := 0

var accumulated_delta := 0.0
var step_pending := true

var display_texture: Texture2DRD

# Mouse position during the previous simulation step.
# 上一次模拟更新时的鼠标位置。
var previous_mouse_position := Vector2.ZERO

# Whether mouse interaction was active.
# 上一次是否处于鼠标交互状态。
var mouse_was_active := false

# Callable used to update dynamic obstacles.
# 用于更新动态障碍物的 Callable。
var obstacle_update_callable: Callable

# ============================================================
# Initialization / 初始化
# ============================================================

func _ready():

	set_process(false)

	display_texture = Texture2DRD.new()

	# Configure debug visualization.
	# 配置 Debug 可视化材质。
	if SHOW_PRESSURE or SHOW_DIVERGENCE:

		var debug_material := ShaderMaterial.new()

		debug_material.shader = load(
			"res://shaders/divergence_view.gdshader"
		)

		if SHOW_PRESSURE:
			debug_material.set_shader_parameter(
				"debug_scale", 0.01
			)
		else:
			debug_material.set_shader_parameter(
				"debug_scale", 0.5
			)

		$TextureRect.material = debug_material

	else:
		$TextureRect.material = null

	# Wait for the binary collision texture.
	# 等待二值碰撞纹理。
	var obstacle_field = $ObstacleField

	if obstacle_field.preview_texture != null and \
		obstacle_field.preview_texture.texture_rd_rid.is_valid():

		_on_obstacle_ready(
			obstacle_field.obstacle_texture
		)

	else:

		obstacle_field.obstacle_ready.connect(
			_on_obstacle_ready,
			CONNECT_ONE_SHOT
		)

func _on_obstacle_ready(texture_rid: RID):

	# Get the obstacle field node.
	# 获取 ObstacleField 节点。
	var obstacle_field = $ObstacleField


	# Cache the shared wall velocity texture.
	# 缓存共享的边界速度纹理。
	wall_velocity_texture = (
		obstacle_field.wall_velocity_texture
	)


	# Cache the obstacle update function.
	# 缓存障碍物更新函数。
	obstacle_update_callable = Callable(
		obstacle_field,
        "_update_obstacles"
	)


	# Initialize GPU resources on the rendering thread.
	# 在渲染线程上初始化 GPU 资源。
	RenderingServer.call_on_render_thread(
		_initialize_gpu.bind(texture_rid)
	)

# ============================================================
# GPU Initialization / GPU 初始化
# ============================================================

func _initialize_gpu(obstacle_rid: RID):

	rd = RenderingServer.get_rendering_device()

	if rd == null:
		return

	# Store the shared obstacle texture RID.
	# 保存共享障碍物纹理的 RID。
	obstacle_texture = obstacle_rid

	if not obstacle_texture.is_valid():
		return


	# --------------------------------------------------------
	# Create Shaders and Pipelines
	# 创建 Shader 和 Pipeline
	# --------------------------------------------------------

	init_shader = _load_shader(
		"res://shaders/initialize_density.glsl"
	)
	init_pipeline = rd.compute_pipeline_create(init_shader)


	velocity_shader = _load_shader(
		"res://shaders/initialize_velocity.glsl"
	)
	velocity_pipeline = rd.compute_pipeline_create(
		velocity_shader
	)


	ping_shader = _load_shader(
		"res://shaders/advect_density.glsl"
	)
	ping_pipeline = rd.compute_pipeline_create(ping_shader)


	velocity_advect_shader = _load_shader(
		"res://shaders/advect_velocity.glsl"
	)
	velocity_advect_pipeline = rd.compute_pipeline_create(
		velocity_advect_shader
	)


	divergence_shader = _load_shader(
		"res://shaders/divergence.glsl"
	)
	divergence_pipeline = rd.compute_pipeline_create(
		divergence_shader
	)


	pressure_shader = _load_shader(
		"res://shaders/pressure_solver.glsl"
	)
	pressure_pipeline = rd.compute_pipeline_create(
		pressure_shader
	)


	projection_shader = _load_shader(
		"res://shaders/pressure_projection.glsl"
	)
	projection_pipeline = rd.compute_pipeline_create(
		projection_shader
	)


	injection_shader = _load_shader(
		"res://shaders/inject_fluid.glsl"
	)
	injection_pipeline = rd.compute_pipeline_create(
		injection_shader
	)


	# --------------------------------------------------------
	# Create Textures
	# 创建纹理
	# --------------------------------------------------------

	for i in range(2):

		textures[i] = _create_texture()

		velocity_textures[i] = _create_texture(
			RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
		)

		pressure_textures[i] = _create_texture(
			RenderingDevice.DATA_FORMAT_R32_SFLOAT
		)

	divergence_texture = _create_texture(
		RenderingDevice.DATA_FORMAT_R32_SFLOAT
	)


	# --------------------------------------------------------
	# Initialization Uniform Sets
	# 初始化 Uniform Set
	# --------------------------------------------------------

	init_uniform_set = rd.uniform_set_create(
		[
			_create_image_uniform(textures[0], 0)
		],
		init_shader,
		0
	)

	velocity_uniform_set = rd.uniform_set_create(
		[
			_create_image_uniform(velocity_textures[0], 0)
		],
		velocity_shader,
		0
	)


	# --------------------------------------------------------
	# Velocity Advection Uniform Sets
	# 速度平流 Uniform Set
	# --------------------------------------------------------

	for i in range(2):

		velocity_advect_uniform_sets[i] = \
			_create_obstacle_uniform_set(
				velocity_advect_shader,
				[
					velocity_textures[i],
					velocity_textures[1 - i]
				]
			)


	# --------------------------------------------------------
	# Density Advection Uniform Sets
	# 密度平流 Uniform Set
	# --------------------------------------------------------

	for d in range(2):

		for v in range(2):

			var set_index := d * 2 + v

			ping_uniform_sets[set_index] = \
				_create_obstacle_uniform_set(
					ping_shader,
					[
						textures[d],
						textures[1 - d],
						velocity_textures[v]
					]
				)


	# --------------------------------------------------------
	# Divergence Uniform Sets
	# 散度计算 Uniform Set
	# --------------------------------------------------------

	for i in range(2):

		divergence_uniform_sets[i] = \
			_create_obstacle_uniform_set(
				divergence_shader,
				[
					velocity_textures[i],
					divergence_texture
				]
			)


	# --------------------------------------------------------
	# Pressure Solver Uniform Sets
	# 压力求解 Uniform Set
	# --------------------------------------------------------

	for i in range(2):

		pressure_uniform_sets[i] = \
			_create_obstacle_uniform_set(
				pressure_shader,
				[
					pressure_textures[i],
					pressure_textures[1 - i],
					divergence_texture
				]
			)


	# --------------------------------------------------------
	# Pressure Projection Uniform Sets
	# 压力投影 Uniform Set
	# --------------------------------------------------------

	for v in range(2):

		for p in range(2):

			var set_index := v * 2 + p

			projection_uniform_sets[set_index] = \
				_create_obstacle_uniform_set(
					projection_shader,
					[
						velocity_textures[v],
						velocity_textures[1 - v],
						pressure_textures[p]
					]
				)


	# --------------------------------------------------------
	# Mouse Injection Uniform Sets
	# 鼠标注入 Uniform Set
	# --------------------------------------------------------

	for d in range(2):

		for v in range(2):

			var set_index := d * 2 + v

			injection_uniform_sets[set_index] = \
				_create_obstacle_uniform_set(
					injection_shader,
					[
						textures[d],
						velocity_textures[v]
					]
				)


	# --------------------------------------------------------
	# Initialize Vorticity Resources
	# 初始化涡量相关资源
	# --------------------------------------------------------

	_initialize_vorticity()


	# --------------------------------------------------------
	# Initialize Simulation Fields
	# 初始化模拟场
	# --------------------------------------------------------

	if START_EMPTY:

		rd.texture_clear(
			textures[0],
			Color(0.0, 0.0, 0.0, 1.0),
			0, 1, 0, 1
		)

		rd.texture_clear(
			velocity_textures[0],
			Color(0.0, 0.0, 0.0, 0.0),
			0, 1, 0, 1
		)

	else:

		_dispatch(
			init_pipeline,
			init_uniform_set
		)

		_dispatch(
			velocity_pipeline,
			velocity_uniform_set
		)


	# Calculate initial divergence.
	# 计算初始散度。
	_dispatch(
		divergence_pipeline,
		divergence_uniform_sets[velocity_read_index]
	)

	# Solve initial pressure.
	# 求解初始压力。
	_solve_pressure()

	# Project initial velocity.
	# 对初始速度场进行压力投影。
	_project_velocity()

	# Display the selected texture.
	# 显示选定的纹理。
	call_deferred(
		"_publish_texture",
		_get_display_texture()
	)


# ============================================================
# Shader Loading / Shader 加载
# ============================================================

func _load_shader(path: String) -> RID:

	var shader_file: RDShaderFile = load(path)

	var shader_spirv := shader_file.get_spirv()

	return rd.shader_create_from_spirv(shader_spirv)


# ============================================================
# Texture Creation / 纹理创建
# ============================================================

func _create_texture(
	data_format: RenderingDevice.DataFormat =
		RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
) -> RID:

	var texture_format := RDTextureFormat.new()

	texture_format.format = data_format
	texture_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D

	texture_format.width = RESOLUTION
	texture_format.height = RESOLUTION

	texture_format.depth = 1
	texture_format.array_layers = 1
	texture_format.mipmaps = 1

	# Allow storage access, sampling and texture clearing.
	# 允许 Storage Image 访问、纹理采样和纹理清空。
	texture_format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT |
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT |
		RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	)

	return rd.texture_create(
		texture_format,
		RDTextureView.new(),
		[]
	)


# ============================================================
# Uniform Creation / Uniform 创建
# ============================================================

func _create_image_uniform(
	texture_rid: RID,
	binding_index: int
) -> RDUniform:

	var uniform := RDUniform.new()

	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding_index

	uniform.add_id(texture_rid)

	return uniform


# ============================================================
# Compute Dispatch / Compute Shader 调度
# ============================================================

func _dispatch(
	pipeline: RID,
	uniform_set: RID,
	push_constants: PackedByteArray = PackedByteArray()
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

	# Upload optional push constants.
	# 上传可选的 Push Constants。
	if not push_constants.is_empty():

		rd.compute_list_set_push_constant(
			compute_list,
			push_constants,
			push_constants.size()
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


# ============================================================
# Pressure Solver / 压力求解
# ============================================================

func _solve_pressure():

	# Reset the pressure read index.
	# 重置压力场的读取索引。
	pressure_read_index = 0

	# Initialize the pressure field to zero.
	# 将初始压力场清零。
	rd.texture_clear(
		pressure_textures[0],
		Color(0.0, 0.0, 0.0, 0.0),
		0,
		1,
		0,
		1
	)

	# Iteratively solve the pressure equation.
	# 通过多次迭代求解压力方程。
	for i in range(PRESSURE_ITERATIONS):

		# Execute one Jacobi iteration.
		# 执行一次 Jacobi 迭代。
		_dispatch(
			pressure_pipeline,
			pressure_uniform_sets[pressure_read_index]
		)

		# Swap the pressure textures.
		# 交换压力纹理的读写角色。
		pressure_read_index = 1 - pressure_read_index
		
# ============================================================
# Pressure Projection / 压力投影
# ============================================================

func _project_velocity():

	# Skip projection if disabled.
	# 如果禁用了压力投影，则跳过计算。
	if not ENABLE_PROJECTION:
		return

	# Select the correct uniform set.
	# 根据当前索引选择正确的 Uniform Set。
	var set_index := velocity_read_index * 2 + pressure_read_index

	# Execute pressure projection.
	# 执行压力投影。
	_dispatch(
		projection_pipeline,
		projection_uniform_sets[set_index]
	)

	# Swap the velocity ping-pong textures.
	# 交换速度场纹理的读写角色。
	velocity_read_index = 1 - velocity_read_index

	# Recalculate divergence for debug visualization.
	# 重新计算散度，用于 Debug 可视化。
	if SHOW_DIVERGENCE:

		_dispatch(
			divergence_pipeline,
			divergence_uniform_sets[velocity_read_index]
		)

# ============================================================
# Mouse Injection / 鼠标注入
# ============================================================

func _inject_fluid(
	injection_constants: PackedByteArray
):

	# Skip injection when mouse interaction is inactive.
	# 当鼠标未处于交互状态时，跳过注入。
	if injection_constants.is_empty():
		return

	# Select the current density and velocity textures.
	# 选择当前密度场和速度场纹理。
	var set_index := read_index * 2 + velocity_read_index

	# Execute mouse injection.
	# 执行鼠标注入。
	_dispatch(
		injection_pipeline,
		injection_uniform_sets[set_index],
		injection_constants
	)

# ============================================================
# Vorticity Initialization / 涡量初始化
# ============================================================

func _initialize_vorticity():

	# Create the curl shader and pipeline.
	# 创建旋度 Shader 和 Pipeline。
	curl_shader = _load_shader(
		"res://shaders/curl.glsl"
	)

	curl_pipeline = rd.compute_pipeline_create(
		curl_shader
	)


	# Create the vorticity confinement shader and pipeline.
	# 创建涡度约束 Shader 和 Pipeline。
	vorticity_shader = _load_shader(
		"res://shaders/vorticity_confinement.glsl"
	)

	vorticity_pipeline = rd.compute_pipeline_create(
		vorticity_shader
	)


	# Create the R32F curl texture.
	# 创建 R32F 旋度纹理。
	curl_texture = _create_texture(
		RenderingDevice.DATA_FORMAT_R32_SFLOAT
	)


	# Create uniform sets for both velocity textures.
	# 为两张速度场纹理创建 Uniform Set。
	for i in range(2):

		curl_uniform_sets[i] = \
			_create_obstacle_uniform_set(
				curl_shader,
				[
					velocity_textures[i],
					curl_texture
				]
			)

		vorticity_uniform_sets[i] = \
			_create_obstacle_uniform_set(
				vorticity_shader,
				[
					velocity_textures[i],
					curl_texture
				]
			)

# ============================================================
# Vorticity Confinement / 涡量约束
# ============================================================

func _apply_vorticity(
	push_constants: PackedByteArray
):

	# Skip vorticity confinement when disabled.
	# 当涡量约束强度为零时，跳过计算。
	if VORTICITY_STRENGTH <= 0.0:
		return


	# Pass 1: Calculate curl.
	# 第一阶段：计算速度场旋度。
	_dispatch(
		curl_pipeline,
		curl_uniform_sets[velocity_read_index]
	)


	# Pass 2: Apply vorticity confinement force.
	# 第二阶段：应用涡量约束力。
	_dispatch(
		vorticity_pipeline,
		vorticity_uniform_sets[velocity_read_index],
		push_constants
	)
	

func _create_obstacle_uniform_set(
	shader: RID,
	images: Array[RID]
) -> RID:

	var uniforms: Array[RDUniform] = []


	# Bind the original image resources.
	# 绑定原有的 Image 资源。
	for i in range(images.size()):

		uniforms.append(
			_create_image_uniform(
				images[i],
				i
			)
		)


	# Bind the obstacle collision texture.
	# 绑定障碍物碰撞纹理。
	uniforms.append(
		_create_image_uniform(
			obstacle_texture,
			images.size()
		)
	)


	# Add wall velocity only to shaders that require it.
	# 仅为需要边界速度的 Shader 绑定对应纹理。
	if shader == divergence_shader or shader == projection_shader:

		uniforms.append(
			_create_image_uniform(
				wall_velocity_texture,
				images.size() + 1
			)
		)


	# Create and return the uniform set.
	# 创建并返回 Uniform Set。
	return rd.uniform_set_create(
		uniforms,
		shader,
		0
	)
# ============================================================
# Simulation Update / 模拟更新
# ============================================================

func _process(delta: float):

	accumulated_delta += delta

	var texture_rect: TextureRect = $TextureRect

	# Get mouse position in TextureRect local space.
	# 获取 TextureRect 局部空间中的鼠标位置。
	var mouse_local := texture_rect.get_local_mouse_position()

	# Check whether the mouse is inside the simulation area.
	# 检查鼠标是否位于模拟区域内。
	var mouse_inside := Rect2(
		Vector2.ZERO,
		texture_rect.size
	).has_point(mouse_local)

	# Check whether mouse interaction is active.
	# 检查鼠标交互是否激活。
	var mouse_active := (
		Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		and mouse_inside
	)

	if not mouse_active:
		mouse_was_active = false


	# Wait until the previous simulation step is published.
	# 等待上一次模拟调度的结果发布。
	if step_pending:
		return

	var elapsed_time := accumulated_delta
	var delta_time := minf(elapsed_time, 0.05)

	accumulated_delta = 0.0
	step_pending = true


	# Empty parameters mean no mouse injection.
	# 空参数表示不执行鼠标注入。
	var injection_constants := PackedByteArray()


	if mouse_active:

		# Convert local position to normalized UV coordinates.
		# 将局部空间位置转换为归一化 UV 坐标。
		var mouse_uv := mouse_local / texture_rect.size

		# Convert UV coordinates to simulation grid coordinates.
		# 将 UV 坐标转换为模拟网格坐标。
		var mouse_position := mouse_uv * float(RESOLUTION)

		var mouse_velocity := Vector2.ZERO

		if mouse_was_active:

			# Calculate mouse velocity in grid cells per second.
			# 计算鼠标速度，单位为网格单元每秒。
			mouse_velocity = (
				mouse_position - previous_mouse_position
			) / maxf(elapsed_time, 0.0001)

			# Limit extreme mouse velocities.
			# 限制过大的鼠标速度。
			mouse_velocity = mouse_velocity.limit_length(
				MAX_MOUSE_SPEED
			)
		
		else:
			# Generate a random color for a new stroke.
			# 为新的一次绘制生成随机颜色。
			injection_color = Color.from_hsv(
				randf(),
				0.9,
				1.0
			)


		# Save mouse state for the next simulation step.
		# 保存鼠标状态，供下一次模拟更新使用。
		previous_mouse_position = mouse_position
		mouse_was_active = true


		# Pack mouse interaction parameters.
		# 打包鼠标交互参数。
		injection_constants = PackedFloat32Array([
			mouse_position.x,
			mouse_position.y,
			mouse_velocity.x,
			mouse_velocity.y,
			BRUSH_RADIUS,
			DENSITY_STRENGTH,
			VELOCITY_STRENGTH,
			delta_time,
			
			# Color data/颜色数据
			injection_color.r,
			injection_color.g,
			injection_color.b,
			injection_color.a
		]).to_byte_array()


	# Pass simulation and mouse data to the rendering thread.
	# 将模拟参数与鼠标数据传递给渲染线程。
	RenderingServer.call_on_render_thread(
		_simulate.bind(
			delta_time,
			injection_constants
		)
	)


func _simulate(
	delta_time: float,
	injection_constants: PackedByteArray
):

	# Pack simulation parameters into push constants.
	# 将模拟参数打包到 Push Constants。
	var push_constants := PackedFloat32Array([
		delta_time,
		DENSITY_DISSIPATION,
		VELOCITY_DISSIPATION,
		VORTICITY_STRENGTH
	]).to_byte_array()


	# Pass 0: Dynamic Obstacle Update.
	# 第零阶段：动态障碍物更新。
	if obstacle_update_callable.is_valid():

		obstacle_update_callable.call(delta_time)


	# Pass 1: Velocity Advection and Dissipation.
	# 第一阶段：速度平流与耗散。
	_dispatch(
		velocity_advect_pipeline,
		velocity_advect_uniform_sets[velocity_read_index],
		push_constants
	)

	velocity_read_index = 1 - velocity_read_index


	# Pass 2: Mouse Injection.
	# 第二阶段：鼠标注入。
	_inject_fluid(injection_constants)


	# Pass 3: Curl and Vorticity Confinement.
	# 第三阶段：旋度计算与涡量约束。
	_apply_vorticity(push_constants)


	# Pass 4: Divergence.
	# 第四阶段：散度计算。
	_dispatch(
		divergence_pipeline,
		divergence_uniform_sets[velocity_read_index]
	)


	# Pass 5: Pressure Solver.
	# 第五阶段：压力求解。
	_solve_pressure()


	# Pass 6: Pressure Projection.
	# 第六阶段：压力投影。
	_project_velocity()


	# Pass 7: Density Advection and Dissipation.
	# 第七阶段：密度平流与耗散。
	var set_index := read_index * 2 + velocity_read_index

	_dispatch(
		ping_pipeline,
		ping_uniform_sets[set_index],
		push_constants
	)

	read_index = 1 - read_index


	# Display the updated texture.
	# 显示更新后的纹理。
	call_deferred(
		"_publish_texture",
		_get_display_texture()
	)


# ============================================================
# Visualization / 可视化
# ============================================================

func _get_display_texture() -> RID:

	# Display pressure.
	# 显示压力场。
	if SHOW_PRESSURE:

		return pressure_textures[pressure_read_index]

	# Display divergence.
	# 显示散度场。
	if SHOW_DIVERGENCE:

		return divergence_texture

	# Display density.
	# 显示密度场。
	return textures[read_index]


func _publish_texture(texture_rid: RID):

	if not is_inside_tree():
		return

	display_texture.texture_rd_rid = texture_rid

	if $TextureRect.texture != display_texture:

		$TextureRect.texture = display_texture

		$TextureRect.size = Vector2(
			DISPLAY_SIZE,
			DISPLAY_SIZE
		)

	step_pending = false

	set_process(not FREEZE_SIMULATION)


# ============================================================
# Resource Cleanup / 资源释放
# ============================================================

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


	# Free uniform sets.
	# 释放 Uniform Set。
	for resource in [
		init_uniform_set,
		velocity_uniform_set
	]:

		if resource.is_valid() and \
			rd.uniform_set_is_valid(resource):

			rd.free_rid(resource)


	var uniform_set_groups := [
		ping_uniform_sets,
		velocity_advect_uniform_sets,
		divergence_uniform_sets,
		pressure_uniform_sets,
		projection_uniform_sets,
		injection_uniform_sets,
		curl_uniform_sets,
		vorticity_uniform_sets
	]

	for group in uniform_set_groups:

		for resource in group:

			if resource.is_valid() and \
				rd.uniform_set_is_valid(resource):

				rd.free_rid(resource)


	# Free pipelines and shaders.
	# 释放 Pipeline 和 Shader。
	for resource in [
		init_pipeline,
		velocity_pipeline,
		ping_pipeline,
		velocity_advect_pipeline,
		divergence_pipeline,
		pressure_pipeline,
		projection_pipeline,
		injection_pipeline,
		curl_pipeline,
		vorticity_pipeline,

		init_shader,
		velocity_shader,
		ping_shader,
		velocity_advect_shader,
		divergence_shader,
		pressure_shader,
		projection_shader,
		injection_shader,
		curl_shader,
		vorticity_shader
	]:

		if resource.is_valid():
			rd.free_rid(resource)


	# Free GPU textures owned by the fluid solver.
	# 释放由流体求解器管理的 GPU 纹理。
	for resource in [
		textures[0],
		textures[1],
		velocity_textures[0],
		velocity_textures[1],
		divergence_texture,
		pressure_textures[0],
		pressure_textures[1],
		curl_texture
	]:

		if resource.is_valid():
			rd.free_rid(resource)


	# Do not free the shared obstacle texture.
	# 不释放共享障碍物纹理。
	obstacle_texture = RID()
